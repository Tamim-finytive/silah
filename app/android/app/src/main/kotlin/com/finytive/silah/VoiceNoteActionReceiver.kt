package com.finytive.silah

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class VoiceNoteActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_TOGGLE_VOICE = "com.finytive.silah.ACTION_TOGGLE_VOICE"
        const val ACTION_STOP_VOICE = "com.finytive.silah.ACTION_STOP_VOICE"

        const val EXTRA_NOTIF_ID = "extra_notif_id"
        const val EXTRA_TITLE = "extra_title"
        const val EXTRA_BODY = "extra_body"
        const val EXTRA_AUDIO_URL = "extra_audio_url"
        const val EXTRA_PAYLOAD = "extra_payload"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        when (intent?.action) {
            ACTION_TOGGLE_VOICE -> {
                val notifId = intent.getIntExtra(EXTRA_NOTIF_ID, -1)
                val audioUrl = intent.getStringExtra(EXTRA_AUDIO_URL).orEmpty()
                if (notifId == -1 || audioUrl.isBlank()) return
                VoiceNotePlayer.toggle(
                    context = context,
                    notifId = notifId,
                    title = intent.getStringExtra(EXTRA_TITLE).orEmpty(),
                    body = intent.getStringExtra(EXTRA_BODY).orEmpty(),
                    audioUrl = audioUrl,
                    payloadJson = intent.getStringExtra(EXTRA_PAYLOAD).orEmpty(),
                )
            }
            ACTION_STOP_VOICE -> {
                val notifId = intent.getIntExtra(EXTRA_NOTIF_ID, -1)
                if (notifId != -1) {
                    VoiceNotePlayer.stopIfMatching(notifId)
                }
            }
        }
    }
}
