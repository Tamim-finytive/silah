import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { existsSync, readFileSync } from 'fs';
import { applicationDefault, cert, initializeApp, getApps, App, ServiceAccount } from 'firebase-admin/app';
import { getMessaging, MulticastMessage } from 'firebase-admin/messaging';

@Injectable()
export class FirebaseService implements OnModuleInit {
  private readonly logger = new Logger(FirebaseService.name);
  private app: App | null = null;

  onModuleInit() {
    this.initializeFirebaseApp();
  }

  private initializeFirebaseApp(): App | null {
    if (this.app) {
      return this.app;
    }

    try {
      const existingApps = getApps();
      if (existingApps.length > 0) {
        this.app = existingApps[0]!;
        this.logger.log('✓ Firebase Admin already initialized');
        return this.app;
      }

      const rawJson = process.env.FIREBASE_SERVICE_ACCOUNT_JSON?.trim();
      const accountPath = process.env.FIREBASE_SERVICE_ACCOUNT_PATH?.trim();

      let serviceAccount: (ServiceAccount & { project_id?: string; private_key?: string }) | null = null;
      if (rawJson) {
        const unquoted =
          (rawJson.startsWith("'") && rawJson.endsWith("'")) ||
          (rawJson.startsWith('"') && rawJson.endsWith('"'))
            ? rawJson.slice(1, -1)
            : rawJson;
        serviceAccount = JSON.parse(unquoted);
      } else if (accountPath && existsSync(accountPath)) {
        serviceAccount = JSON.parse(readFileSync(accountPath, 'utf8'));
      }

      if (serviceAccount?.private_key) {
        serviceAccount.private_key = serviceAccount.private_key.replace(/\\n/g, '\n');
      }

      const projectId =
        process.env.FIREBASE_PROJECT_ID?.trim() ||
        serviceAccount?.project_id ||
        serviceAccount?.projectId ||
        process.env.GCLOUD_PROJECT ||
        'silah-2036a';

      const credential = serviceAccount ? cert(serviceAccount) : applicationDefault();

      this.app = initializeApp({ credential, projectId });
      this.logger.log(`Firebase Admin SDK initialized for project ${projectId}`);
      return this.app;
    } catch (error) {
      this.logger.warn(`Firebase Admin SDK could not initialize; push delivery is unavailable: ${error}`);
      return null;
    }
  }

  /**
   * Send push notification to multiple FCM device tokens
   */
  async sendPushNotification(
    tokens: string[],
    title: string,
    body: string,
    data: Record<string, string> = {},
    options?: { androidDataOnly?: boolean },
  ): Promise<{ successCount: number; failureCount: number; invalidTokens: string[] }> {
    if (!tokens || tokens.length === 0) {
      this.logger.log('[FCM] No tokens provided to send notification');
      return { successCount: 0, failureCount: 0, invalidTokens: [] };
    }

    // Deduplicate tokens
    const uniqueTokens = Array.from(new Set(tokens.filter((t) => typeof t === 'string' && t.trim().length > 0)));
    this.logger.log(`[FCM] Sending push notification "${title}" to ${uniqueTokens.length} device(s)`);

    const firebaseApp = this.app ?? this.initializeFirebaseApp();
    if (!firebaseApp) {
      this.logger.error(
        '[FCM] Firebase Admin SDK is not initialized. Check FIREBASE_SERVICE_ACCOUNT_JSON (must be valid single-line JSON) in backend/.env.',
      );
      return { successCount: 0, failureCount: uniqueTokens.length, invalidTokens: [] };
    }

    try {
      const pushType = (data.type || '').toUpperCase();
      const useAndroidDataOnly =
        options?.androidDataOnly === true ||
        pushType === 'BROADCAST' ||
        pushType === 'MASJID_NOTICE';

      // Announcement pushes omit the top-level `notification` block so Android
      // always routes them through SilahFirebaseMessagingService.onMessageReceived
      // (foreground, background, and killed) for full voice readout + local display,
      // while iOS still receives an APNs alert payload.
      const message: MulticastMessage = useAndroidDataOnly
        ? {
            tokens: uniqueTokens,
            data: {
              ...data,
              title,
              body,
              click_action: 'FLUTTER_NOTIFICATION_CLICK',
            },
            android: {
              priority: 'high',
            },
            apns: {
              payload: {
                aps: {
                  alert: {
                    title,
                    body,
                  },
                  sound: 'default',
                },
              },
            },
          }
        : {
            tokens: uniqueTokens,
            notification: {
              title,
              body,
            },
            data: {
              ...data,
              title,
              body,
              click_action: 'FLUTTER_NOTIFICATION_CLICK',
            },
            android: {
              priority: 'high',
              notification: {
                sound: 'default',
                channelId: 'silah_announcements',
              },
            },
            apns: {
              payload: {
                aps: {
                  sound: 'default',
                },
              },
            },
          };

      const response = await getMessaging(firebaseApp).sendEachForMulticast(message);
      const failureSummary = new Map<string, number>();
      const invalidTokens = response.responses.flatMap((result, index) => {
        if (!result.success && result.error) {
          const code = result.error.code || 'unknown';
          const reason = `${code}: ${result.error.message || 'Unknown error'}`;
          failureSummary.set(reason, (failureSummary.get(reason) ?? 0) + 1);
        }
        const code = result.error?.code;
        return code === 'messaging/registration-token-not-registered' ||
            code === 'messaging/invalid-registration-token' ||
            code === 'messaging/mismatched-credential'
            ? [uniqueTokens[index]]
            : [];
      });
      this.logger.log(`[FCM] Notification sent: ${response.successCount} succeeded, ${response.failureCount} failed`);
      if (failureSummary.size > 0) {
        for (const [reason, count] of failureSummary.entries()) {
          this.logger.warn(`[FCM] Failure (${count}x): ${reason}`);
        }
      }

      return {
        successCount: response.successCount,
        failureCount: response.failureCount,
        invalidTokens,
      };
    } catch (error) {
      this.logger.error(`[FCM] Failed to dispatch multicast notification: ${error}`);
      return { successCount: 0, failureCount: uniqueTokens.length, invalidTokens: [] };
    }
  }
}
