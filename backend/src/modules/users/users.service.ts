import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ConflictException,
  ForbiddenException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../common/prisma/prisma.service';
import { UpdateProfileDto, CreateUserDto, AddFamilyMemberDto } from './dto/users.dto';

@Injectable()
export class UsersService {
  constructor(private prisma: PrismaService) {}

  async getProfile(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: {
        memberships: {
          include: { masjid: true },
        },
        masjidAdmins: {
          include: { masjid: true, role: true },
        },
      },
    });
    if (!user) {
      throw new NotFoundException('User not found');
    }
    return user;
  }

  async updateProfile(userId: string, dto: UpdateProfileDto) {
    return this.prisma.user.update({
      where: { id: userId },
      data: dto,
    });
  }

  async createUser(dto: CreateUserDto) {
    const existing = await this.prisma.user.findUnique({ where: { phone: dto.phone } });
    if (existing) {
      throw new BadRequestException('User with this mobile number already exists');
    }

    const userData: any = {
      phone: dto.phone,
      name: dto.name,
      address: dto.address,
      isSuperAdmin: dto.isSuperAdmin || false,
      isOnboarded: true,
      isActive: true,
    };

    return this.prisma.user.create({
      data: userData,
    });
  }

  async listAllUsers(query?: { search?: string; page?: number; limit?: number }) {
    const page = query?.page || 1;
    const limit = Math.min(100, Math.max(1, query?.limit || 20));
    const skip = (page - 1) * limit;

    const where: any = {};
    if (query?.search) {
      where.OR = [
        { name: { contains: query.search, mode: 'insensitive' } },
        { phone: { contains: query.search } },
      ];
    }

    const [total, items] = await Promise.all([
      this.prisma.user.count({ where }),
      this.prisma.user.findMany({
        where,
        skip,
        take: limit,
        orderBy: { createdAt: 'desc' },
      }),
    ]);

    return { total, page, limit, items };
  }

  async setUserActive(userId: string, isActive: boolean, adminUserId: string) {
    if (userId === adminUserId && !isActive) {
      throw new BadRequestException('Cannot deactivate your own account');
    }
    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) throw new NotFoundException('User not found');
    if (user.isSuperAdmin && !isActive) {
      const activeSuperAdmins = await this.prisma.user.count({ where: { isSuperAdmin: true, isActive: true } });
      if (activeSuperAdmins <= 1) throw new BadRequestException('At least one active Super Admin must remain');
    }
    return this.prisma.user.update({ where: { id: userId }, data: { isActive } });
  }

  async deleteUser(userId: string, adminUserId: string) {
    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException('User not found');
    }

    if (userId === adminUserId) {
      throw new BadRequestException('Cannot delete your own Super Admin account');
    }

    return this.prisma.$transaction(async (tx) => {
      // Reassign or cleanup entities authored by this user so foreign keys don't violate
      await tx.masjid.updateMany({ where: { createdBy: userId }, data: { createdBy: adminUserId } });
      await tx.announcement.updateMany({ where: { createdBy: userId }, data: { createdBy: adminUserId } });
      await tx.specialSchedule.updateMany({ where: { createdBy: userId }, data: { createdBy: adminUserId } });
      await tx.sandhaPlan.updateMany({ where: { createdBy: userId }, data: { createdBy: adminUserId } });
      await tx.sandhaPayment.updateMany({ where: { recordedBy: userId }, data: { recordedBy: adminUserId } });
      await tx.sandhaPayment.deleteMany({ where: { userId } });
      await tx.sandhaPlanMember.updateMany({ where: { userId }, data: { userId: null } });
      await tx.prayerTime.updateMany({ where: { updatedBy: userId }, data: { updatedBy: adminUserId } });

      // Delete user relations
      await tx.masjidAdmin.deleteMany({ where: { userId } });
      await tx.membership.deleteMany({ where: { userId } });
      await tx.device.deleteMany({ where: { userId } });
      await tx.notificationPref.deleteMany({ where: { userId } });

      return tx.user.delete({ where: { id: userId } });
    });
  }

  private phoneVariants(rawPhone: string): { normalized: string; raw10: string } {
    const cleaned = rawPhone.trim().replace(/[\s\-()]/g, '');
    const digits = cleaned.replace(/\D/g, '');
    const raw10 = digits.length >= 10 ? digits.slice(-10) : digits;
    const normalized =
      digits.length === 10 && !cleaned.startsWith('+')
        ? `+91${digits}`
        : digits.length === 12 && digits.startsWith('91') && !cleaned.startsWith('+')
          ? `+${digits}`
          : cleaned;
    return { normalized, raw10 };
  }

  async getFamilyInfo(userId: string) {
    const currentUser = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, phone: true },
    });
    if (!currentUser) {
      throw new NotFoundException('User not found');
    }

    const { normalized, raw10 } = this.phoneVariants(currentUser.phone);
    const memberOf = await this.prisma.familyMember.findFirst({
      where: {
        NOT: { familyHeadId: userId },
        OR: [
          { memberUserId: userId },
          { phone: normalized },
          ...(raw10.length === 10 ? [{ phone: raw10 }] : []),
        ],
      },
      include: {
        familyHead: {
          select: { id: true, name: true, phone: true },
        },
      },
      orderBy: { createdAt: 'asc' },
    });

    if (memberOf) {
      return {
        role: 'MEMBER' as const,
        canPaySandha: false,
        familyHead: {
          id: memberOf.familyHead.id,
          name: memberOf.familyHead.name,
          phone: memberOf.familyHead.phone,
          relationship: memberOf.relationship,
        },
        members: [],
      };
    }

    const members = await this.prisma.familyMember.findMany({
      where: { familyHeadId: userId },
      include: {
        memberUser: {
          select: { id: true, name: true, phone: true },
        },
      },
      orderBy: { createdAt: 'asc' },
    });

    return {
      role: 'HEAD' as const,
      canPaySandha: true,
      familyHead: null,
      members: members.map((m) => ({
        id: m.id,
        name: m.name,
        phone: m.phone,
        relationship: m.relationship,
        isLinkedAccount: !!m.memberUserId,
        memberUser: m.memberUser,
        createdAt: m.createdAt,
      })),
    };
  }

  async addFamilyMember(userId: string, dto: AddFamilyMemberDto) {
    const familyInfo = await this.getFamilyInfo(userId);
    if (familyInfo.role === 'MEMBER') {
      throw new ForbiddenException(
        'Only the family head can add family members.',
      );
    }

    const head = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, phone: true },
    });
    if (!head) {
      throw new NotFoundException('User not found');
    }

    let normalizedPhone: string | null = null;
    let linkedUserId: string | null = null;

    if (dto.phone && dto.phone.trim().length > 0) {
      const { normalized, raw10 } = this.phoneVariants(dto.phone);
      const headPhone = this.phoneVariants(head.phone);
      if (normalized === headPhone.normalized || (raw10.length === 10 && raw10 === headPhone.raw10)) {
        throw new BadRequestException('You cannot add your own mobile number as a family member.');
      }
      normalizedPhone = normalized;

      const existingInAnyFamily = await this.prisma.familyMember.findFirst({
        where: {
          OR: [
            { phone: normalized },
            ...(raw10.length === 10 ? [{ phone: raw10 }] : []),
          ],
        },
        select: { id: true, familyHeadId: true },
      });
      if (existingInAnyFamily) {
        if (existingInAnyFamily.familyHeadId === userId) {
          throw new ConflictException('A family member with this mobile number is already added.');
        }
        throw new ConflictException('This mobile number is already linked to another family.');
      }

      const linkedUser = await this.prisma.user.findFirst({
        where: {
          OR: [
            { phone: normalized },
            ...(raw10.length === 10 ? [{ phone: raw10 }] : []),
            { phone: dto.phone.trim() },
          ],
        },
        select: { id: true },
      });

      if (linkedUser) {
        const linkedAsHead = await this.prisma.familyMember.findFirst({
          where: { familyHeadId: linkedUser.id },
          select: { id: true },
        });
        if (linkedAsHead) {
          throw new ConflictException(
            'This account is already registered as a family head of another household.',
          );
        }
        linkedUserId = linkedUser.id;
      }
    }

    const created = await this.prisma.familyMember.create({
      data: {
        familyHeadId: userId,
        memberUserId: linkedUserId,
        name: dto.name.trim(),
        phone: normalizedPhone,
        relationship: dto.relationship,
      },
      include: {
        memberUser: {
          select: { id: true, name: true, phone: true },
        },
      },
    });

    return {
      id: created.id,
      name: created.name,
      phone: created.phone,
      relationship: created.relationship,
      isLinkedAccount: !!created.memberUserId,
      memberUser: created.memberUser,
      createdAt: created.createdAt,
    };
  }

  async removeFamilyMember(userId: string, memberId: string) {
    const existing = await this.prisma.familyMember.findFirst({
      where: { id: memberId, familyHeadId: userId },
      select: { id: true },
    });
    if (!existing) {
      throw new NotFoundException('Family member not found.');
    }
    await this.prisma.familyMember.delete({ where: { id: memberId } });
    return { success: true, message: 'Family member removed.' };
  }
}
