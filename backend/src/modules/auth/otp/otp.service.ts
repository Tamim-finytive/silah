import { Injectable, Logger, BadRequestException } from '@nestjs/common';
import { randomInt } from 'crypto';
import { PrismaService } from '../../../common/prisma/prisma.service';
import { SmsService } from '../sms/sms.service';

const OTP_EXPIRY_MINUTES = 5;
const MAX_OTP_ATTEMPTS = 5;

export interface SendOtpResult {
  success: boolean;
  message: string;
  expiresInSeconds: number;
  expiresAt: string;
  smsDispatched: boolean;
  debugOtp?: string;
}

@Injectable()
export class OtpService {
  private readonly logger = new Logger(OtpService.name);

  constructor(
    private prisma: PrismaService,
    private smsService: SmsService,
  ) {}

  normalizePhone(phone: string): string {
    const cleaned = phone.trim().replace(/[\s\-()]/g, '');
    const digits = cleaned.replace(/\D/g, '');
    if (digits.length === 10 && !cleaned.startsWith('+')) {
      return `+91${digits}`;
    }
    if (digits.length === 12 && digits.startsWith('91') && !cleaned.startsWith('+')) {
      return `+${digits}`;
    }
    return cleaned;
  }

  async generateAndSendOtp(rawPhone: string): Promise<SendOtpResult> {
    const phone = this.normalizePhone(rawPhone);
    const otp = randomInt(100000, 1000000).toString();
    const ttlMinutes = OTP_EXPIRY_MINUTES;
    const expiresInSeconds = ttlMinutes * 60;
    const expiresAt = new Date(Date.now() + expiresInSeconds * 1000);

    await this.prisma.otpVerification.updateMany({
      where: { phone, isUsed: false },
      data: { isUsed: true },
    });

    const createdRecord = await this.prisma.otpVerification.create({
      data: {
        phone,
        otp,
        expiresAt,
      },
    });

    let smsResult;
    try {
      smsResult = await this.smsService.sendOtpSms(phone, otp, ttlMinutes);
    } catch (error) {
      await this.prisma.otpVerification.update({
        where: { id: createdRecord.id },
        data: { isUsed: true },
      });
      throw error;
    }

    if (process.env.NODE_ENV !== 'production') {
      this.logger.debug('OTP code generated and persisted (5m validity).');
    }

    return {
      success: true,
      message: 'OTP sent successfully',
      expiresInSeconds,
      expiresAt: expiresAt.toISOString(),
      smsDispatched: smsResult.delivered,
      ...(process.env.NODE_ENV !== 'production' && !smsResult.delivered
        ? { debugOtp: otp }
        : {}),
    };
  }

  async verifyOtp(rawPhone: string, otp: string): Promise<boolean> {
    const phone = this.normalizePhone(rawPhone);
    const submittedOtp = otp.trim();

    const latestRecord = await this.prisma.otpVerification.findFirst({
      where: {
        phone,
        isUsed: false,
      },
      orderBy: { createdAt: 'desc' },
    });

    if (!latestRecord || latestRecord.expiresAt <= new Date()) {
      throw new BadRequestException(
        'OTP has expired. Request a new code and try again.',
      );
    }

    if (latestRecord.attempts >= MAX_OTP_ATTEMPTS) {
      await this.prisma.otpVerification.update({
        where: { id: latestRecord.id },
        data: { isUsed: true },
      });
      throw new BadRequestException(
        'Too many invalid attempts. Request a new OTP and try again.',
      );
    }

    if (latestRecord.otp !== submittedOtp) {
      const updated = await this.prisma.otpVerification.update({
        where: { id: latestRecord.id },
        data: { attempts: { increment: 1 } },
      });
      if (updated.attempts >= MAX_OTP_ATTEMPTS) {
        await this.prisma.otpVerification.update({
          where: { id: latestRecord.id },
          data: { isUsed: true },
        });
      }
      throw new BadRequestException('OTP is invalid');
    }

    await this.prisma.otpVerification.update({
      where: { id: latestRecord.id },
      data: { isUsed: true },
    });

    return true;
  }
}
