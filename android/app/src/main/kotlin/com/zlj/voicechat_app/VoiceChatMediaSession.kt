package com.zlj.voicechat_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.media.session.MediaSession
import android.os.Build
import android.view.KeyEvent

class VoiceChatMediaSession(private val context: Context) {
    private val mediaSession = MediaSession(context, "VoiceChat")
    private var eventCallback: ((String) -> Unit)? = null
    private var isRegistered = false

    private val mediaButtonReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (Intent.ACTION_MEDIA_BUTTON == intent.action) {
                val keyEvent = intent.getParcelableExtra<KeyEvent>(Intent.EXTRA_KEY_EVENT)
                keyEvent?.let { handleKeyEvent(it) }
                abortBroadcast()
            }
        }
    }

    fun setEventCallback(callback: (String) -> Unit) {
        eventCallback = callback
    }

    init {
        mediaSession.setFlags(
            MediaSession.FLAG_HANDLES_MEDIA_BUTTONS or
            MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS
        )

        mediaSession.setCallback(object : MediaSession.Callback() {
            override fun onPlay() {
                eventCallback?.invoke("onButtonDown")
            }

            override fun onPause() {
                eventCallback?.invoke("onButtonUp")
            }
        })
    }

    fun activate() {
        mediaSession.isActive = true
        if (!isRegistered) {
            val filter = IntentFilter(Intent.ACTION_MEDIA_BUTTON)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.registerReceiver(mediaButtonReceiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                filter.priority = IntentFilter.SYSTEM_HIGH_PRIORITY
                context.registerReceiver(mediaButtonReceiver, filter)
            }
            isRegistered = true
        }
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audioManager.requestAudioFocus(
            null, AudioManager.STREAM_MUSIC,
            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
        )
    }

    fun deactivate() {
        mediaSession.isActive = false
        if (isRegistered) {
            try {
                context.unregisterReceiver(mediaButtonReceiver)
            } catch (_: IllegalArgumentException) {
            }
            isRegistered = false
        }
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audioManager.abandonAudioFocus(null)
    }

    private fun handleKeyEvent(event: KeyEvent) {
        when (event.keyCode) {
            KeyEvent.KEYCODE_HEADSETHOOK -> {
                when (event.action) {
                    KeyEvent.ACTION_DOWN -> eventCallback?.invoke("onButtonDown")
                    KeyEvent.ACTION_UP -> eventCallback?.invoke("onButtonUp")
                }
            }
        }
    }
}