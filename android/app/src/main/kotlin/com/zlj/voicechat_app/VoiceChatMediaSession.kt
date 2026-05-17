package com.zlj.voicechat_app

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.view.KeyEvent
import androidx.media.session.MediaSessionCompat

class VoiceChatMediaSession(private val context: Context) {
    private val mediaSession = MediaSessionCompat(context, "VoiceChat")
    private var eventCallback: ((String) -> Unit)? = null

    fun setEventCallback(callback: (String) -> Unit) {
        eventCallback = callback
    }

    init {
        mediaSession.setFlags(
            MediaSessionCompat.FLAG_HANDLES_MEDIA_BUTTONS or
            MediaSessionCompat.FLAG_HANDLES_TRANSPORT_CONTROLS
        )

        mediaSession.setCallback(object : MediaSessionCompat.Callback() {
            override fun onMediaButtonEvent(mediaButtonEvent: Intent?): Boolean {
                val keyEvent = mediaButtonEvent?.getParcelableExtra<KeyEvent>(Intent.EXTRA_KEY_EVENT)
                keyEvent?.let { handleKeyEvent(it) }
                return true
            }
        })
    }

    fun activate() {
        mediaSession.isActive = true
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audioManager.requestAudioFocus(
            null, AudioManager.STREAM_MUSIC,
            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
        )
    }

    fun deactivate() {
        mediaSession.isActive = false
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