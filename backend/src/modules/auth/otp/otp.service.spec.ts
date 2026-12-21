import { BadRequestException, ServiceUnavailableException } from '@nestjs/common';
import { SmsService } from '../sms/sms.service';
import { OtpService } from './otp.service';

describe('SmsService & OtpService', () => {
  const originalEnv = process.env;

  beforeEach(() => {
    process.env = { ...originalEnv };
    jest.restoreAllMocks();
  });

  afterAll(() => {
    process.env = originalEnv;
  });

  it('builds the exact DLT message template and calls Nettyfish SendSMS', async () => {
    process.env.NETTYFISH_API_KEY = 'test-api-key';
    process.env.NETTYFISH_CLIENT_ID = 'test-client-id';
    process.env.NETTYFISH_SENDER_ID = 'FINYTV';
    process.env.NETTYFISH_VALIDITY_PERIOD = '5m';

    const fetchMock = jest.spyOn(global, 'fetch').mockResolvedValue({
      ok: true,
      text: async () =>
        JSON.stringify({
          ErrorCode: '000',
          ErrorMessage: 'Success',
          JobId: 'job-123',
        }),
    } as Response);

    const smsService = new SmsService();
    const logSpy = jest.spyOn((smsService as any).logger, 'log');
    const result = await smsService.sendOtpSms('+919876543210', '482913', 5);

    expect(result).toEqual({
      delivered: true,
      providerMessageId: 'job-123',
    });
    expect(logSpy).toHaveBeenCalledWith(
      expect.stringContaining('[Nettyfish] Request params:'),
    );
    const loggedRequestCall = logSpy.mock.calls.find((call) =>
      String(call[0]).includes('[Nettyfish] Request params:'),
    );
    expect(String(loggedRequestCall?.[0])).not.toContain('test-api-key');
    expect(String(loggedRequestCall?.[0])).not.toContain('test-client-id');
    expect(String(loggedRequestCall?.[0])).not.toContain('482913');
    expect(fetchMock).toHaveBeenCalledTimes(1);

    const [url, init] = fetchMock.mock.calls[0];
    expect(url).toBe('https://sms.nettyfish.com/api/v2/SendSMS');
    expect(init?.method).toBe('POST');
    expect(JSON.parse(init?.body as string)).toEqual({
      SenderId: 'FINYTV',
      ValidityPeriod: '5m',
      Message:
        'Dear User. Use 482913 as your Silah login code. This OTP is valid for 5 minutes. Never share it with anyone, even if they claim to be from Silah.By FINYTIVE',
      MobileNumbers: '9876543210',
      ApiKey: 'test-api-key',
      ClientId: 'test-client-id',
    });
  });

  it('throws ServiceUnavailableException in production when Nettyfish credentials are missing', async () => {
    process.env.NODE_ENV = 'production';
    delete process.env.NETTYFISH_API_KEY;
    delete process.env.NETTYFISH_CLIENT_ID;
    delete process.env.NETTYFISH_SENDER_ID;

    const smsService = new SmsService();
    await expect(
      smsService.sendOtpSms('+919876543210', '123456', 5),
    ).rejects.toThrow(ServiceUnavailableException);
  });

  it('generates a 6-digit OTP with 5-minute expiry and verifies matching/invalid/expired codes', async () => {
    const createMock = jest.fn().mockResolvedValue({ id: 'otp-1' });
    const updateManyMock = jest.fn().mockResolvedValue({ count: 0 });
    const findFirstMock = jest.fn();
    const updateMock = jest.fn().mockResolvedValue({});

    const prismaMock = {
      otpVerification: {
        updateMany: updateManyMock,
        create: createMock,
        findFirst: findFirstMock,
        update: updateMock,
      },
    } as any;

    const smsServiceMock = {
      sendOtpSms: jest.fn().mockResolvedValue({ delivered: true }),
    } as any;

    const otpService = new OtpService(prismaMock, smsServiceMock);

    const before = Date.now();
    const sendResult = await otpService.generateAndSendOtp('9876543210');
    const after = Date.now();

    expect(sendResult.success).toBe(true);
    expect(sendResult.expiresInSeconds).toBe(300);
    expect(sendResult.smsDispatched).toBe(true);

    const createdData = createMock.mock.calls[0][0].data;
    expect(createdData.phone).toBe('+919876543210');
    expect(createdData.otp).toMatch(/^\d{6}$/);
    const ttlMs = createdData.expiresAt.getTime() - before;
    expect(ttlMs).toBeGreaterThanOrEqual(299000);
    expect(createdData.expiresAt.getTime() - after).toBeLessThanOrEqual(300500);
    expect(smsServiceMock.sendOtpSms).toHaveBeenCalledWith(
      '+919876543210',
      createdData.otp,
      5,
    );

    // Mismatch increments attempts and throws 'OTP is invalid'
    findFirstMock.mockResolvedValueOnce({
      id: 'otp-1',
      phone: '+919876543210',
      otp: '123456',
      expiresAt: new Date(Date.now() + 60_000),
      isUsed: false,
      attempts: 0,
    });
    updateMock.mockResolvedValueOnce({ attempts: 1 });

    await expect(otpService.verifyOtp('9876543210', '999999')).rejects.toThrow(
      new BadRequestException('OTP is invalid'),
    );
    expect(updateMock).toHaveBeenCalledWith({
      where: { id: 'otp-1' },
      data: { attempts: { increment: 1 } },
    });

    // Matching valid OTP succeeds and marks record used
    findFirstMock.mockResolvedValueOnce({
      id: 'otp-1',
      phone: '+919876543210',
      otp: '123456',
      expiresAt: new Date(Date.now() + 60_000),
      isUsed: false,
      attempts: 1,
    });

    await expect(otpService.verifyOtp('9876543210', '123456')).resolves.toBe(
      true,
    );
    expect(updateMock).toHaveBeenLastCalledWith({
      where: { id: 'otp-1' },
      data: { isUsed: true },
    });

    // Expired OTP is rejected
    findFirstMock.mockResolvedValueOnce({
      id: 'otp-1',
      phone: '+919876543210',
      otp: '123456',
      expiresAt: new Date(Date.now() - 1000),
      isUsed: false,
      attempts: 0,
    });

    await expect(otpService.verifyOtp('9876543210', '123456')).rejects.toThrow(
      BadRequestException,
    );
  });
});
