package com.finytive.silah

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.util.Log
import java.util.Locale

object TtsManager {
    private const val TAG = "SilahTTS"
    private const val DEDUP_WINDOW_MS = 5000L

    private var tts: TextToSpeech? = null
    private var isInitialized = false
    private val pendingUtterances = mutableListOf<String>()
    private var lastSpokenKey: String? = null
    private var lastSpokenAtMs: Long = 0L

    fun init(context: Context) {
        if (tts != null) return
        Handler(Looper.getMainLooper()).post {
            if (tts != null) return@post
            try {
                tts = TextToSpeech(context.applicationContext) { status ->
                    Handler(Looper.getMainLooper()).post {
                        if (status == TextToSpeech.SUCCESS) {
                            isInitialized = true
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                                tts?.setAudioAttributes(
                                    AudioAttributes.Builder()
                                        .setUsage(AudioAttributes.USAGE_MEDIA)
                                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                                        .build()
                                )
                            }
                            val result = tts?.setLanguage(Locale.getDefault())
                            if (result == TextToSpeech.LANG_MISSING_DATA ||
                                result == TextToSpeech.LANG_NOT_SUPPORTED
                            ) {
                                tts?.language = Locale.US
                            }
                            if (pendingUtterances.isNotEmpty()) {
                                val toSpeak = pendingUtterances.toList()
                                pendingUtterances.clear()
                                speakPartsInternal(toSpeak)
                            }
                        } else {
                            Log.e(TAG, "TTS initialization failed with status: $status")
                        }
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error initializing TTS", e)
            }
        }
    }

    fun speak(context: Context, text: String) {
        speakAnnouncement(context, title = text, body = null)
    }

    fun speakAnnouncement(
        context: Context,
        title: String?,
        body: String?,
        messageId: String? = null,
    ) {
        val cleanTitle = title?.trim().orEmpty()
        val cleanBody = body?.trim().orEmpty()
        val parts = buildList {
            if (cleanTitle.isNotEmpty()) add(cleanTitle)
            if (cleanBody.isNotEmpty() && cleanBody != cleanTitle) add(cleanBody)
        }
        if (parts.isEmpty()) return

        val dedupKey = messageId?.trim()?.takeIf { it.isNotEmpty() } ?: parts.joinToString("|")
        val now = System.currentTimeMillis()
        synchronized(this) {
            if (dedupKey == lastSpokenKey && (now - lastSpokenAtMs) < DEDUP_WINDOW_MS) {
                return
            }
            lastSpokenKey = dedupKey
            lastSpokenAtMs = now
        }

        Handler(Looper.getMainLooper()).post {
            if (tts == null || !isInitialized) {
                pendingUtterances.clear()
                pendingUtterances.addAll(parts)
                init(context)
            } else {
                speakPartsInternal(parts)
            }
        }
    }

    private fun applyLanguageForText(text: String) {
        val engine = tts ?: return
        val hasTamil = text.any { it.code in 0x0B80..0x0BFF }
        if (hasTamil) {
            val taLocale = Locale.forLanguageTag("ta-IN")
            val res = engine.setLanguage(taLocale)
            if (res == TextToSpeech.LANG_MISSING_DATA || res == TextToSpeech.LANG_NOT_SUPPORTED) {
                engine.language = Locale.getDefault()
            }
        } else {
            val res = engine.setLanguage(Locale.getDefault())
            if (res == TextToSpeech.LANG_MISSING_DATA || res == TextToSpeech.LANG_NOT_SUPPORTED) {
                engine.language = Locale.US
            }
        }
    }

    private fun speakPartsInternal(parts: List<String>) {
        val engine = tts ?: return
        try {
            parts.forEachIndexed { index, part ->
                applyLanguageForText(part)
                val queueMode = if (index == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
                if (index > 0) {
                    engine.playSilentUtterance(250L, TextToSpeech.QUEUE_ADD, "silah_tts_pause_$index")
                }
                engine.speak(part, queueMode, null, "silah_announcement_$index")
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error speaking announcement", e)
        }
    }

    fun stop() {
        try {
            pendingUtterances.clear()
            tts?.stop()
        } catch (_: Exception) {}
    }
}
