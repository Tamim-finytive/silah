import { Injectable, UnauthorizedException, Logger } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { PrismaService } from '../../common/prisma/prisma.service';
import { OtpService } from './otp/otp.service';
import { SendOtpDto, VerifyOtpDto, RefreshTokenDto, CheckUserDto, RegisterUserDto, DeviceTokenDto } from './dto/auth.dto';
import { JwtPayload } from './strategies/jwt.strategy';

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);

  constructor(
    private prisma: PrismaService,
    private jwtService: JwtService,
    private otpService: OtpService,
  ) {}

  async checkUser(dto: CheckUserDto) {
    const raw10 = dto.phone.trim().replace(/\D/g, '').slice(-10);
    const normalized = raw10.length === 10 ? `+91${raw10}` : this.otpService.normalizePhone(dto.phone);

    const user = await this.prisma.user.findFirst({
      where: {
        OR: [
          { phone: normalized },
          { phone: raw10 },
          { phone: dto.phone.trim() },
        ],
      },
      include: {
        memberships: true,
        masjidAdmins: { include: { role: true, masjid: true } },
      },
    });

    if (user) {
      return {
        exists: true,
        isOnboarded: user.isOnboarded,
        isSuperAdmin: user.isSuperAdmin,
        isMasjidAdmin: (user.masjidAdmins?.length ?? 0) > 0,
        name: user.name,
        hasMasjid: user.memberships.length > 0,
      };
    }

    return {
      exists: false,
      isOnboarded: false,
      isSuperAdmin: false,
      isMasjidAdmin: false,
    };
  }

  async loginDirect(dto: CheckUserDto) {
    const raw10 = dto.phone.trim().replace(/\D/g, '').slice(-10);
    const normalized = raw10.length === 10 ? `+91${raw10}` : this.otpService.normalizePhone(dto.phone);
    const phone = normalized;

    let user = await this.prisma.user.findFirst({
      where: {
        OR: [
          { phone: normalized },
          { phone: raw10 },
          { phone: dto.phone.trim() },
        ],
      },
      include: {
        memberships: true,
        masjidAdmins: { include: { role: true, masjid: true } },
      },
    });

    if (!user) {
      return {
        exists: false,
        message: 'User does not exist. Please register.',
      };
    }

    if (!user.isActive) {
      throw new UnauthorizedException('This account has been disabled');
    }

    await this.autoLinkSandhaRecords(user.id, user.phone);
    const tokens = await this.generateTokens(user.id, user.phone, user.isSuperAdmin);

    return {
      exists: true,
      user: {
        id: user.id,
        phone: user.phone,
        name: user.name,
        address: user.address,
        isOnboarded: user.isOnboarded,
        isSuperAdmin: user.isSuperAdmin,
        hasMasjid: user.memberships.length > 0,
        primaryMasjidId: user.memberships.find((m) => m.isPrimary)?.masjidId ?? user.memberships[0]?.masjidId,
        adminRoles: user.masjidAdmins.map((ma: any) => ({
          masjidId: ma.masjidId,
          masjidName: ma.masjid?.name,
          masjidNameTa: ma.masjid?.nameTa,
          role: ma.role?.name,
        })),
      },
      tokens,
      hasMasjid: user.memberships.length > 0,
    };
  }

  async register(dto: RegisterUserDto) {
    const raw10 = dto.phone.trim().replace(/\D/g, '').slice(-10);
    const normalized = raw10.length === 10 ? `+91${raw10}` : this.otpService.normalizePhone(dto.phone);

    const existing = await this.prisma.user.findFirst({
      where: {
        OR: [
          { phone: normalized },
          { phone: raw10 },
          { phone: dto.phone.trim() },
        ],
      },
    });

    const user = existing
      ? await this.prisma.user.update({
          where: { id: existing.id },
          data: {
            name: dto.name,
            address: dto.address,
            isOnboarded: true,
            isActive: true,
          },
          include: {
            masjidAdmins: { include: { role: true, masjid: true } },
            memberships: true,
          },
        })
      : await this.prisma.user.create({
          data: {
            phone: normalized,
            name: dto.name,
            address: dto.address,
            isOnboarded: true,
            isSuperAdmin: false,
            isActive: true,
          },
          include: {
            masjidAdmins: { include: { role: true, masjid: true } },
            memberships: true,
          },
        });

    await this.autoLinkSandhaRecords(user.id, user.phone);
    const tokens = await this.generateTokens(user.id, user.phone, user.isSuperAdmin);

    return {
      user: {
        id: user.id,
        phone: user.phone,
        name: user.name,
        address: user.address,
        isOnboarded: user.isOnboarded,
        isSuperAdmin: user.isSuperAdmin,
        hasMasjid: user.memberships.length > 0,
        adminRoles: user.masjidAdmins.map((ma: any) => ({
          masjidId: ma.masjidId,
          masjidName: ma.masjid?.name,
          masjidNameTa: ma.masjid?.nameTa,
          role: ma.role?.name,
        })),
      },
      tokens,
    };
  }

  async updateDeviceToken(userId: string, dto: DeviceTokenDto) {
    const platform = dto.platform?.toUpperCase() === 'IOS' ? 'IOS' : 'ANDROID';
    await this.prisma.device.upsert({
      where: { fcmToken: dto.fcmToken },
      update: {
        userId,
        platform: platform as any,
        lastActiveAt: new Date(),
        isActive: true,
      },
      create: {
        fcmToken: dto.fcmToken,
        userId,
        platform: platform as any,
        isActive: true,
      },
    });
    return { success: true, message: 'FCM device token registered' };
  }

  async sendOtp(dto: SendOtpDto) {
    return this.otpService.generateAndSendOtp(dto.phone);
  }

  async verifyOtp(dto: VerifyOtpDto) {
    const raw10 = dto.phone.trim().replace(/\D/g, '').slice(-10);
    const normalized = raw10.length === 10 ? `+91${raw10}` : this.otpService.normalizePhone(dto.phone);
    await this.otpService.verifyOtp(dto.phone, dto.otp);

    // Find or create user by mobile number
    let user = await this.prisma.user.findFirst({
      where: {
        OR: [
          { phone: normalized },
          { phone: raw10 },
          { phone: dto.phone.trim() },
        ],
      },
      include: {
        memberships: true,
        masjidAdmins: {
          include: { role: true, masjid: true },
        },
      },
    });

    if (user && !user.isActive) {
      throw new UnauthorizedException('This account has been disabled');
    }

    let isNewUser = false;
    if (!user) {
      isNewUser = true;
      user = await this.prisma.user.create({
        data: {
          phone: normalized,
          name: 'User',
          isSuperAdmin: false,
          isActive: true,
        },
        include: {
          memberships: true,
          masjidAdmins: {
            include: { role: true, masjid: true },
          },
        },
      });
      this.logger.log(`Created new user with mobile: ${normalized}`);
    }

    // Auto-link Sandha records by phone number
    await this.autoLinkSandhaRecords(user.id, user.phone);

    // Generate tokens
    const tokens = await this.generateTokens(user.id, user.phone, user.isSuperAdmin);

    return {
      user: {
        id: user.id,
        phone: user.phone,
        name: user.name,
        address: user.address,
        language: user.language,
        isOnboarded: user.isOnboarded,
        isSuperAdmin: user.isSuperAdmin,
        hasMasjid: user.memberships.length > 0,
        primaryMasjidId:
          user.memberships.find((m) => m.isPrimary)?.masjidId ??
          user.memberships[0]?.masjidId,
        adminRoles: user.masjidAdmins.map((ma: any) => ({
          masjidId: ma.masjidId,
          masjidName: ma.masjid?.name,
          masjidNameTa: ma.masjid?.nameTa,
          role: ma.role?.name,
        })),
      },
      tokens,
      isNewUser,
    };
  }

  async refreshToken(dto: RefreshTokenDto) {
    try {
      const payload = this.jwtService.verify<JwtPayload>(dto.refreshToken, {
        secret: process.env.JWT_REFRESH_SECRET || 'masjid_super_secret_jwt_refresh_key_2026',
      });

      const user = await this.prisma.user.findUnique({
        where: { id: payload.sub },
      });

      if (!user || !user.isActive) {
        throw new UnauthorizedException('Invalid refresh token');
      }

      return this.generateTokens(user.id, user.phone, user.isSuperAdmin);
    } catch (err) {
      throw new UnauthorizedException('Expired or invalid refresh token');
    }
  }

  private async generateTokens(userId: string, phone: string, isSuperAdmin: boolean) {
    const payload: JwtPayload = { sub: userId, phone, isSuperAdmin };

    const [accessToken, refreshToken] = await Promise.all([
      this.jwtService.signAsync(payload, {
        secret: process.env.JWT_ACCESS_SECRET || 'masjid_super_secret_jwt_access_key_2026',
        expiresIn: '15m',
      }),
      this.jwtService.signAsync(payload, {
        secret: process.env.JWT_REFRESH_SECRET || 'masjid_super_secret_jwt_refresh_key_2026',
        expiresIn: '120d', // 120 days persistent session
      }),
    ]);

    return {
      accessToken,
      refreshToken,
      expiresIn: 900, // 15 mins in seconds
      refreshExpiresIn: 10368000, // 120 days in seconds
    };
  }

  private async autoLinkSandhaRecords(userId: string, phone: string) {
    try {
      const unlinkedMembers = await this.prisma.sandhaPlanMember.findMany({
        where: {
          phone,
          userId: null,
        },
      });

      if (unlinkedMembers.length > 0) {
        this.logger.log(`Auto-linking ${unlinkedMembers.length} Sandha records to user ${userId}`);
        await this.prisma.sandhaPlanMember.updateMany({
          where: {
            phone,
            userId: null,
          },
          data: {
            userId,
            autoLinked: true,
            linkedAt: new Date(),
          },
        });

        // Also update any previous payments under those member records
        for (const member of unlinkedMembers) {
          await this.prisma.sandhaPayment.updateMany({
            where: {
              planMemberId: member.id,
              userId: null,
            },
            data: {
              userId,
            },
          });
        }
      }
    } catch (e) {
      this.logger.error(`Error during Sandha auto-link: ${e.message}`);
    }

    // Also auto-link any FamilyMember record referencing this user's phone number
    try {
      const digits = phone.replace(/\D/g, '');
      const raw10 = digits.length >= 10 ? digits.slice(-10) : digits;
      await this.prisma.familyMember.updateMany({
        where: {
          memberUserId: null,
          NOT: { familyHeadId: userId },
          OR: [
            { phone },
            ...(raw10.length === 10 ? [{ phone: raw10 }, { phone: `+91${raw10}` }] : []),
          ],
        },
        data: { memberUserId: userId },
      });
    } catch (e) {
      this.logger.error(`Error during family member auto-link: ${e.message}`);
    }
  }
}
