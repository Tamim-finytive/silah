package com.finytive.silah

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.util.Locale

object VoiceNotePlayer {
    private const val TAG = "SilahVoiceNote"
    private const val PROGRESS_INTERVAL_MS = 500L

    private val mainHandler = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var currentNotifId: Int? = null
    private var currentAudioUrl: String? = null
    private var currentTitle: String = ""
    private var currentBody: String = ""
    private var currentPayloadJson: String = ""
    private var isPrepared: Boolean = false
    private var isPreparing: Boolean = false
    private var appContext: Context? = null

    private val progressRunnable = object : Runnable {
        override fun run() {
            val mp = player ?: return
            val ctx = appContext ?: return
            val notifId = currentNotifId ?: return
            val url = currentAudioUrl ?: return
            if (!isPrepared || !mp.isPlaying) return

            val pos = mp.currentPosition
            val dur = mp.duration.coerceAtLeast(1)
            val pct = ((pos * 100L) / dur).toInt().coerceIn(0, 100)
            postVoiceNotification(
                context = ctx,
                notifId = notifId,
                title = currentTitle,
                body = currentBody,
                audioUrl = url,
                payloadJson = currentPayloadJson,
                isPlaying = true,
                progress = pct,
                statusText = "${formatTime(pos)} / ${formatTime(dur)}",
                alertOnce = true,
            )
            mainHandler.postDelayed(this, PROGRESS_INTERVAL_MS)
        }
    }

    fun toggle(
        context: Context,
        notifId: Int,
        title: String,
        body: String,
        audioUrl: String,
        payloadJson: String,
    ) {
        val cleanUrl = audioUrl.trim()
        if (cleanUrl.isEmpty()) return
        val ctx = context.applicationContext
        appContext = ctx

        mainHandler.post {
            val sameNotif = currentNotifId == notifId && currentAudioUrl == cleanUrl
            val mp = player
            if (sameNotif && mp != null) {
                if (isPreparing) {
                    return@post
                }
                if (isPrepared && mp.isPlaying) {
                    mp.pause()
                    mainHandler.removeCallbacks(progressRunnable)
                    val pos = mp.currentPosition
                    val dur = mp.duration.coerceAtLeast(1)
                    val pct = ((pos * 100L) / dur).toInt().coerceIn(0, 100)
                    postVoiceNotification(
                        context = ctx,
                        notifId = notifId,
                        title = title,
                        body = body,
                        audioUrl = cleanUrl,
                        payloadJson = payloadJson,
                        isPlaying = false,
                        progress = pct,
                        statusText = "Paused · ${formatTime(pos)} / ${formatTime(dur)}",
                        alertOnce = true,
                    )
                    return@post
                } else if (isPrepared) {
                    mp.start()
                    postVoiceNotification(
                        context = ctx,
                        notifId = notifId,
                        title = title,
                        body = body,
                        audioUrl = cleanUrl,
                        payloadJson = payloadJson,
                        isPlaying = true,
                        progress = ((mp.currentPosition * 100L) / mp.duration.coerceAtLeast(1))
                            .toInt().coerceIn(0, 100),
                        statusText = "${formatTime(mp.currentPosition)} / ${formatTime(mp.duration)}",
                        alertOnce = true,
                    )
                    mainHandler.removeCallbacks(progressRunnable)
                    mainHandler.postDelayed(progressRunnable, PROGRESS_INTERVAL_MS)
                    return@post
                }
            }

            stopInternal(resetPreviousNotification = true)
            startPlayback(ctx, notifId, title, body, cleanUrl, payloadJson)
        }
    }

    fun stopIfMatching(notifId: Int) {
        mainHandler.post {
            if (currentNotifId == notifId) {
                stopInternal(resetPreviousNotification = false)
            }
        }
    }

    private fun startPlayback(
        ctx: Context,
        notifId: Int,
        title: String,
        body: String,
        audioUrl: String,
        payloadJson: String,
    ) {
        currentNotifId = notifId
        currentAudioUrl = audioUrl
        currentTitle = title
        currentBody = body
        currentPayloadJson = payloadJson
        isPrepared = false
        isPreparing = true

        postVoiceNotification(
            context = ctx,
            notifId = notifId,
            title = title,
            body = body,
            audioUrl = audioUrl,
            payloadJson = payloadJson,
            isPlaying = true,
            progress = 0,
            statusText = "Loading voice note...",
            alertOnce = true,
        )

        try {
            val mp = MediaPlayer().apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                    setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build()
                    )
                }
                setWakeMode(ctx, PowerManager.PARTIAL_WAKE_LOCK)
                setDataSource(audioUrl)
                setOnPreparedListener { readyPlayer ->
                    if (player !== readyPlayer) return@setOnPreparedListener
                    isPreparing = false
                    isPrepared = true
                    try {
                        readyPlayer.start()
                        val dur = readyPlayer.duration.coerceAtLeast(1)
                        postVoiceNotification(
                            context = ctx,
                            notifId = notifId,
                            title = title,
                            body = body,
                            audioUrl = audioUrl,
                            payloadJson = payloadJson,
                            isPlaying = true,
                            progress = 0,
                            statusText = "00:00 / ${formatTime(dur)}",
                            alertOnce = true,
                        )
                        mainHandler.removeCallbacks(progressRunnable)
                        mainHandler.postDelayed(progressRunnable, PROGRESS_INTERVAL_MS)
                        Log.d(TAG, "Playing voice note: $audioUrl")
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to start voice note", e)
                        handleError(ctx, notifId, title, body, audioUrl, payloadJson)
                    }
                }
                setOnCompletionListener { completedPlayer ->
                    if (player !== completedPlayer) return@setOnCompletionListener
                    mainHandler.removeCallbacks(progressRunnable)
                    val dur = completedPlayer.duration.coerceAtLeast(0)
                    stopInternal(resetPreviousNotification = false)
                    postVoiceNotification(
                        context = ctx,
                        notifId = notifId,
                        title = title,
                        body = body,
                        audioUrl = audioUrl,
                        payloadJson = payloadJson,
                        isPlaying = false,
                        progress = 0,
                        statusText = if (dur > 0) "Voice note · ${formatTime(dur)}" else "Voice note",
                        alertOnce = true,
                    )
                }
                setOnErrorListener { errorPlayer, what, extra ->
                    if (player !== errorPlayer) return@setOnErrorListener true
                    Log.e(TAG, "Voice note playback error what=$what extra=$extra url=$audioUrl")
                    handleError(ctx, notifId, title, body, audioUrl, payloadJson)
                    true
                }
            }
            player = mp
            mp.prepareAsync()
        } catch (e: Exception) {
            Log.e(TAG, "Error preparing voice note: $audioUrl", e)
            handleError(ctx, notifId, title, body, audioUrl, payloadJson)
        }
    }

    private fun handleError(
        ctx: Context,
        notifId: Int,
        title: String,
        body: String,
        audioUrl: String,
        payloadJson: String,
    ) {
        stopInternal(resetPreviousNotification = false)
        postVoiceNotification(
            context = ctx,
            notifId = notifId,
            title = title,
            body = body,
            audioUrl = audioUrl,
            payloadJson = payloadJson,
            isPlaying = false,
            progress = 0,
            statusText = "Could not play audio · Tap to retry",
            alertOnce = true,
        )
    }

    private fun stopInternal(resetPreviousNotification: Boolean) {
        mainHandler.removeCallbacks(progressRunnable)
        val prevCtx = appContext
        val prevId = currentNotifId
        val prevUrl = currentAudioUrl
        val prevTitle = currentTitle
        val prevBody = currentBody
        val prevPayload = currentPayloadJson

        val current = player
        player = null
        isPrepared = false
        isPreparing = false
        currentNotifId = null
        currentAudioUrl = null

        if (current != null) {
            try {
                if (current.isPlaying) {
                    current.stop()
                }
            } catch (_: Exception) {
            }
            try {
                current.release()
            } catch (_: Exception) {
            }
        }

        if (resetPreviousNotification && prevCtx != null && prevId != null && prevUrl != null) {
            postVoiceNotification(
                context = prevCtx,
                notifId = prevId,
                title = prevTitle,
                body = prevBody,
                audioUrl = prevUrl,
                payloadJson = prevPayload,
                isPlaying = false,
                progress = 0,
                statusText = "Voice note",
                alertOnce = true,
            )
        }
    }

    fun postVoiceNotification(
        context: Context,
        notifId: Int,
        title: String,
        body: String,
        audioUrl: String,
        payloadJson: String,
        isPlaying: Boolean,
        progress: Int,
        statusText: String,
        alertOnce: Boolean,
    ) {
        val manager = NotificationManagerCompat.from(context)
        if (!manager.areNotificationsEnabled()) {
            Log.w(TAG, "System notifications are disabled for Silah; voice notification suppressed.")
            return
        }

        ensureChannel(context)

        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(SilahFirebaseMessagingService.EXTRA_NOTIFICATION_PAYLOAD, payloadJson)
        }
        val contentIntent = PendingIntent.getActivity(context, notifId, launchIntent, pendingFlags)

        val toggleIntent = Intent(context, VoiceNoteActionReceiver::class.java).apply {
            action = VoiceNoteActionReceiver.ACTION_TOGGLE_VOICE
            putExtra(VoiceNoteActionReceiver.EXTRA_NOTIF_ID, notifId)
            putExtra(VoiceNoteActionReceiver.EXTRA_TITLE, title)
            putExtra(VoiceNoteActionReceiver.EXTRA_BODY, body)
            putExtra(VoiceNoteActionReceiver.EXTRA_AUDIO_URL, audioUrl)
            putExtra(VoiceNoteActionReceiver.EXTRA_PAYLOAD, payloadJson)
        }
        val togglePendingIntent = PendingIntent.getBroadcast(
            context,
            notifId + 100000,
            toggleIntent,
            pendingFlags,
        )

        val deleteIntent = Intent(context, VoiceNoteActionReceiver::class.java).apply {
            action = VoiceNoteActionReceiver.ACTION_STOP_VOICE
            putExtra(VoiceNoteActionReceiver.EXTRA_NOTIF_ID, notifId)
        }
        val deletePendingIntent = PendingIntent.getBroadcast(
            context,
            notifId + 200000,
            deleteIntent,
            pendingFlags,
        )

        val displayTitle = title.ifBlank { "Silah Announcement" }
        val remoteViews = RemoteViews(context.packageName, R.layout.notification_voice_note).apply {
            setTextViewText(R.id.voice_notif_title, displayTitle)
            if (body.isNotBlank()) {
                setViewVisibility(R.id.voice_notif_body, View.VISIBLE)
                setTextViewText(R.id.voice_notif_body, body)
            } else {
                setViewVisibility(R.id.voice_notif_body, View.GONE)
            }
            setImageViewResource(
                R.id.voice_notif_play_btn,
                if (isPlaying) R.drawable.ic_voice_pause else R.drawable.ic_voice_play,
            )
            setOnClickPendingIntent(R.id.voice_notif_play_btn, togglePendingIntent)
            setProgressBar(R.id.voice_notif_progress, 100, progress.coerceIn(0, 100), false)
            setTextViewText(R.id.voice_notif_status, statusText)
        }

        val builder = NotificationCompat.Builder(context, SilahFirebaseMessagingService.CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_silah)
            .setContentTitle(displayTitle)
            .setContentText(body.ifBlank { "Voice note" })
            .setCustomContentView(remoteViews)
            .setCustomBigContentView(remoteViews)
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setOnlyAlertOnce(alertOnce)
            .setAutoCancel(true)
            .setContentIntent(contentIntent)
            .setDeleteIntent(deletePendingIntent)

        if (!alertOnce) {
            builder.setDefaults(NotificationCompat.DEFAULT_ALL)
        }

        try {
            manager.notify(notifId, builder.build())
        } catch (se: SecurityException) {
            Log.w(TAG, "Missing POST_NOTIFICATIONS permission: ${se.message}")
        }
    }

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val sysManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            val channel = NotificationChannel(
                SilahFirebaseMessagingService.CHANNEL_ID,
                SilahFirebaseMessagingService.CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Announcements and important masjid updates"
                enableVibration(true)
            }
            sysManager?.createNotificationChannel(channel)
        }
    }

    private fun formatTime(ms: Int): String {
        val totalSeconds = (ms / 1000).coerceAtLeast(0)
        val minutes = totalSeconds / 60
        val seconds = totalSeconds % 60
        return String.format(Locale.US, "%02d:%02d", minutes, seconds)
    }
}
