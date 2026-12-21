import {
  Injectable,
  Logger,
  ServiceUnavailableException,
  BadGatewayException,
} from '@nestjs/common';

export interface SmsDispatchResult {
  delivered: boolean;
  providerMessageId?: string;
  skippedReason?: string;
}

@Injectable()
export class SmsService {
  private readonly logger = new Logger(SmsService.name);

  private formatMobileNumber(phone: string): string {
    const digits = phone.replace(/\D/g, '');
    if (digits.length === 12 && digits.startsWith('91')) {
      return digits.slice(2);
    }
    if (digits.length === 11 && digits.startsWith('0')) {
      return digits.slice(1);
    }
    if (digits.length > 10 && digits.startsWith('91')) {
      return digits.slice(-10);
    }
    return digits;
  }

  private resolveValidityPeriod(validityMinutes: number): string {
    const configured = process.env.NETTYFISH_VALIDITY_PERIOD?.trim();
    if (configured && /^\d+[hms]$/.test(configured)) {
      return configured;
    }
    return `${validityMinutes}m`;
  }

  private maskSecret(value: string): string {
    if (!value) return '[EMPTY]';
    if (value.length <= 8) return `[REDACTED len=${value.length}]`;
    return `${value.slice(0, 4)}...${value.slice(-4)} (len=${value.length})`;
  }

  buildOtpMessage(otp: string): string {
    return `Dear User. Use ${otp} as your Silah login code. This OTP is valid for 5 minutes. Never share it with anyone, even if they claim to be from Silah.By FINYTIVE`;
  }

  async sendOtpSms(
    phone: string,
    otp: string,
    validityMinutes = 5,
  ): Promise<SmsDispatchResult> {
    const apiUrl =
      process.env.NETTYFISH_API_URL?.trim() ||
      'https://sms.nettyfish.com/api/v2/SendSMS';
    const senderId = process.env.NETTYFISH_SENDER_ID?.trim() || '';
    const apiKey = process.env.NETTYFISH_API_KEY?.trim() || '';
    const clientId = process.env.NETTYFISH_CLIENT_ID?.trim() || '';

    if (!apiKey || !clientId || !senderId) {
      if (process.env.NODE_ENV === 'production') {
        this.logger.error(
          'Nettyfish SMS credentials (NETTYFISH_API_KEY, NETTYFISH_CLIENT_ID, NETTYFISH_SENDER_ID) are missing in production.',
        );
        throw new ServiceUnavailableException(
          'OTP SMS service is not configured. Please contact support.',
        );
      }

      this.logger.warn(
        'Nettyfish SMS credentials are not configured; skipping external SMS dispatch in non-production mode.',
      );
      return {
        delivered: false,
        skippedReason: 'SMS_NOT_CONFIGURED',
      };
    }

    const validityPeriod = this.resolveValidityPeriod(validityMinutes);
    const mobileNumbers = this.formatMobileNumber(phone);
    const message = this.buildOtpMessage(otp);

    const payload = {
      SenderId: senderId,
      ValidityPeriod: validityPeriod,
      Message: message,
      MobileNumbers: mobileNumbers,
      ApiKey: apiKey,
      ClientId: clientId,
    };

    const sanitizedParams = {
      url: apiUrl,
      SenderId: senderId,
      ValidityPeriod: validityPeriod,
      MobileNumbers: mobileNumbers,
      Message: this.buildOtpMessage('******'),
      ApiKey: this.maskSecret(apiKey),
      ClientId: this.maskSecret(clientId),
    };
    this.logger.log(
      `[Nettyfish] Request params: ${JSON.stringify(sanitizedParams)}`,
    );

    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 15000);

    try {
      const response = await fetch(apiUrl, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Accept: 'application/json',
        },
        body: JSON.stringify(payload),
        signal: controller.signal,
      });

      const rawText = await response.text();
      this.logger.log(
        `[Nettyfish] Response HTTP ${response.status}: ${rawText || '<empty>'}`,
      );
      let parsed: any = null;
      try {
        parsed = rawText ? JSON.parse(rawText) : null;
      } catch {
        parsed = null;
      }

      if (!response.ok) {
        this.logger.error(
          `Nettyfish SMS API returned HTTP ${response.status}`,
        );
        throw new BadGatewayException(
          'Failed to send OTP SMS. Please try again.',
        );
      }

      if (parsed && typeof parsed === 'object') {
        const errorCode = parsed.ErrorCode ?? parsed.errorCode;
        const isSuccessCode =
          errorCode === undefined ||
          errorCode === null ||
          errorCode === 0 ||
          errorCode === '0' ||
          errorCode === '000';

        if (!isSuccessCode) {
          const desc =
            parsed.ErrorDescription ||
            parsed.ErrorMessage ||
            parsed.Message ||
            'Gateway error';
          this.logger.error(
            `Nettyfish SMS rejected request (ErrorCode=${String(errorCode)}, Error=${String(desc)})`,
          );
          throw new BadGatewayException(
            'Unable to send OTP SMS right now. Please try again.',
          );
        }

        const firstMsg = Array.isArray(parsed.Data)
          ? parsed.Data[0]
          : Array.isArray(parsed.MessageData)
            ? parsed.MessageData[0]
            : null;
        const messageId =
          firstMsg?.MessageId?.toString() ||
          parsed.JobId?.toString() ||
          undefined;

        this.logger.log(
          `OTP SMS dispatched via Nettyfish (Job/MessageId=${messageId ?? 'ok'})`,
        );
        return {
          delivered: true,
          providerMessageId: messageId,
        };
      }

      this.logger.log('OTP SMS dispatched via Nettyfish');
      return { delivered: true };
    } catch (error) {
      if (
        error instanceof ServiceUnavailableException ||
        error instanceof BadGatewayException
      ) {
        throw error;
      }
      const messageText =
        error instanceof Error ? error.message : 'Unknown network error';
      this.logger.error(`Nettyfish SMS request failed: ${messageText}`);
      throw new BadGatewayException(
        'Failed to reach SMS service. Please try again.',
      );
    } finally {
      clearTimeout(timeout);
    }
  }
}
