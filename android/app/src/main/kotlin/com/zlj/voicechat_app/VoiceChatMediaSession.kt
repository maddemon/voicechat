package com.zlj.voicechat_app

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import android.util.Log
import android.view.KeyEvent

class VoiceChatMediaSession(private val context: Context) {
    private val mediaSession = MediaSessionCompat(context, "VoiceChat")
    private var eventCallback: ((String) -> Unit)? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var audioFocusChangeListener: AudioManager.OnAudioFocusChangeListener? = null
    private var lastButtonEventTime = 0L
    private val debounceHandler = Handler(Looper.getMainLooper())
    private var pendingButtonEvent: Runnable? = null

    val compatSession get() = mediaSession
    val sessionToken get() = mediaSession.sessionToken

    fun setEventCallback(callback: (String) -> Unit) {
        eventCallback = callback
    }

    init {
        mediaSession.setFlags(
            MediaSessionCompat.FLAG_HANDLES_MEDIA_BUTTONS or
            MediaSessionCompat.FLAG_HANDLES_TRANSPORT_CONTROLS
        )

        mediaSession.setCallback(object : MediaSessionCompat.Callback() {
            override fun onMediaButtonEvent(mediaButtonIntent: Intent?): Boolean {
                val keyEvent = mediaButtonIntent?.getParcelableExtra<KeyEvent>(Intent.EXTRA_KEY_EVENT)
                keyEvent?.let { event ->
                    Log.d("MediaButton", "onMediaButtonEvent keyCode=${event.keyCode} keyName=${KeyEvent.keyCodeToString(event.keyCode)} action=${if (event.action == KeyEvent.ACTION_DOWN) "DOWN" else "UP"} repeatCount=${event.repeatCount}")

                    when (event.keyCode) {
                        KeyEvent.KEYCODE_HEADSETHOOK,
                        KeyEvent.KEYCODE_MEDIA_PLAY,
                        KeyEvent.KEYCODE_MEDIA_PAUSE,
                        KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
                        KeyEvent.KEYCODE_MEDIA_NEXT,
                        KeyEvent.KEYCODE_MEDIA_PREVIOUS -> {
                            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                                val currentTime = System.currentTimeMillis()
                                if (currentTime - lastButtonEventTime < 150) {
                                    Log.d("MediaButton", "忽略快速重复按键，间隔=${currentTime - lastButtonEventTime}ms")
                                    return true
                                }
                                lastButtonEventTime = currentTime
                                eventCallback?.invoke("onButtonDown")
                            }
                            if (event.action == KeyEvent.ACTION_UP) {
                                eventCallback?.invoke("onButtonUp")
                            }
                            return true
                        }
                    }
                }
                return super.onMediaButtonEvent(mediaButtonIntent)
            }

            override fun onPlay() {
                Log.d("MediaButton", "onPlay -> start recording")
                eventCallback?.invoke("onButtonDown")
                updatePlaybackState(true)
            }

            override fun onPause() {
                Log.d("MediaButton", "onPause -> stop recording")
                eventCallback?.invoke("onButtonDown")
                updatePlaybackState(false)
            }

            override fun onSkipToNext() {
                Log.d("MediaButton", "onSkipToNext -> toggle recording")
                eventCallback?.invoke("onButtonDown")
            }

            override fun onSkipToPrevious() {
                Log.d("MediaButton", "onSkipToPrevious -> toggle recording")
                eventCallback?.invoke("onButtonDown")
            }

            override fun onStop() {
                Log.d("MediaButton", "onStop")
                eventCallback?.invoke("onButtonUp")
                updatePlaybackState(false)
            }
        })
    }

    fun activate() {
        mediaSession.isActive = true
        Log.d("MediaButton", "MediaSession activated")

        val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
        if (launchIntent != null) {
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_IMMUTABLE
            } else {
                0
            }
            mediaSession.setSessionActivity(
                PendingIntent.getActivity(context, 0, launchIntent, flags)
            )
        }

        val metadataBuilder = MediaMetadataCompat.Builder()
            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, "VoiceChat 语音助手")
            .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, "蓝牙对话模式")
            .putString(MediaMetadataCompat.METADATA_KEY_ALBUM, "VoiceChat")
            .putLong(MediaMetadataCompat.METADATA_KEY_DURATION, -1L)
        mediaSession.setMetadata(metadataBuilder.build())

        updatePlaybackState(true)
        requestAudioFocus()
    }

    fun deactivate() {
        mediaSession.isActive = false
        abandonAudioFocus()
        Log.d("MediaButton", "MediaSession deactivated")
    }

    private fun updatePlaybackState(isPlaying: Boolean) {
        val state = if (isPlaying) PlaybackStateCompat.STATE_PLAYING else PlaybackStateCompat.STATE_PAUSED
        val stateBuilder = PlaybackStateCompat.Builder()
            .setState(state, PlaybackStateCompat.PLAYBACK_POSITION_UNKNOWN, 1.0f)
            .setActions(
                PlaybackStateCompat.ACTION_PLAY or
                PlaybackStateCompat.ACTION_PAUSE or
                PlaybackStateCompat.ACTION_PLAY_PAUSE or
                PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
                PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
                PlaybackStateCompat.ACTION_STOP
            )
        mediaSession.setPlaybackState(stateBuilder.build())
    }

    @Suppress("DEPRECATION")
    private fun requestAudioFocus() {
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audioFocusChangeListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
            Log.d("MediaButton", "AudioFocus change: $focusChange")
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build()
            val focusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(audioAttributes)
                .setOnAudioFocusChangeListener(audioFocusChangeListener!!)
                .setAcceptsDelayedFocusGain(true)
                .build()
            audioFocusRequest = focusRequest
            val result = audioManager.requestAudioFocus(focusRequest)
            Log.d("MediaButton", "requestAudioFocus (API 26+) result=$result")
        } else {
            doRequestAudioFocus(audioManager)
        }
    }

    @Suppress("DEPRECATION")
    private fun doRequestAudioFocus(audioManager: AudioManager) {
        val result = audioManager.requestAudioFocus(
            audioFocusChangeListener,
            AudioManager.STREAM_MUSIC,
            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
        )
        Log.d("MediaButton", "requestAudioFocus (legacy) result=$result")
    }

    private fun abandonAudioFocus() {
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && audioFocusRequest != null) {
            audioManager.abandonAudioFocusRequest(audioFocusRequest!!)
        } else {
            @Suppress("DEPRECATION")
            audioManager.abandonAudioFocus(audioFocusChangeListener)
        }
    }
}
