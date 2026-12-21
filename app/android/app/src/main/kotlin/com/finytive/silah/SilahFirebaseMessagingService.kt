package com.finytive.silah

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService
import org.json.JSONObject

class SilahFirebaseMessagingService : FlutterFirebaseMessagingService() {
    companion object {
        const val CHANNEL_ID = "silah_announcements"
        const val CHANNEL_NAME = "Masjid announcements"
        const val EXTRA_NOTIFICATION_PAYLOAD = "silah_notification_payload"
    }

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        val type = remoteMessage.data["type"]?.trim()?.uppercase().orEmpty()
        val isAnnouncement = type == "MASJID_NOTICE" || type == "BROADCAST"

        val title = remoteMessage.notification?.title
            ?: remoteMessage.data["title"]
            ?: ""
        val body = remoteMessage.notification?.body
            ?: remoteMessage.data["body"]
            ?: ""
        val audioUrl = remoteMessage.data["audioUrl"]?.trim().orEmpty()

        if (isAnnouncement && (audioUrl.isNotEmpty() || title.isNotBlank() || body.isNotBlank())) {
            val payload = JSONObject().apply {
                for ((k, v) in remoteMessage.data) {
                    put(k, v)
                }
                put("title", title)
                put("body", body)
                put("opened", true)
            }.toString()
            val notifId = ((remoteMessage.messageId?.hashCode() ?: System.currentTimeMillis().toInt()) and 0x7fffffff)

            if (audioUrl.isNotEmpty()) {
                Log.d("SilahFCM", "Showing expanded voice note notification: $title")
                VoiceNotePlayer.postVoiceNotification(
                    context = applicationContext,
                    notifId = notifId,
                    title = title,
                    body = body,
                    audioUrl = audioUrl,
                    payloadJson = payload,
                    isPlaying = false,
                    progress = 0,
                    statusText = "Voice note · Tap play",
                    alertOnce = false,
                )
            } else if (remoteMessage.notification == null) {
                showAnnouncementNotification(remoteMessage, title, body)
            }
        }

        super.onMessageReceived(remoteMessage)
    }

    private fun showAnnouncementNotification(
        remoteMessage: RemoteMessage,
        title: String,
        body: String,
    ) {
        val manager = NotificationManagerCompat.from(applicationContext)
        if (!manager.areNotificationsEnabled()) {
            Log.w("SilahFCM", "System notifications are disabled for Silah; status bar notification suppressed.")
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val sysManager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Announcements and important masjid updates"
                enableVibration(true)
            }
            sysManager?.createNotificationChannel(channel)
        }

        val payload = JSONObject().apply {
            for ((k, v) in remoteMessage.data) {
                put(k, v)
            }
            put("title", title)
            put("body", body)
            put("opened", true)
        }.toString()

        val notifId = ((remoteMessage.messageId?.hashCode() ?: System.currentTimeMillis().toInt()) and 0x7fffffff)
        val launchIntent = Intent(applicationContext, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_NOTIFICATION_PAYLOAD, payload)
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val pendingIntent = PendingIntent.getActivity(
            applicationContext,
            notifId,
            launchIntent,
            pendingFlags,
        )

        val notification = NotificationCompat.Builder(applicationContext, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_silah)
            .setContentTitle(title.ifBlank { "Silah Announcement" })
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()

        try {
            manager.notify(notifId, notification)
            Log.d("SilahFCM", "Posted status bar notification id=$notifId")
        } catch (se: SecurityException) {
            Log.w("SilahFCM", "Missing POST_NOTIFICATIONS permission: ${se.message}")
        }
    }
}
