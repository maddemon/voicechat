package com.zlj.voicechat_app

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.util.Log

class SilentAudioPlayer {
    private var audioTrack: AudioTrack? = null
    @Volatile
    private var isActive = false

    fun start() {
        if (isActive) return
        Log.d("SilentAudio", "start")

        val sampleRate = 16000
        val minBufferSize = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )

        audioTrack = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(sampleRate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(minBufferSize)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()

        val silence = ShortArray(minBufferSize / 2)
        audioTrack?.write(silence, 0, silence.size)
        audioTrack?.play()
        isActive = true

        android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
            try {
                audioTrack?.pause()
                Log.d("SilentAudio", "AudioTrack paused - MediaSession stays active")
            } catch (e: Exception) {
                Log.e("SilentAudio", "pause error: $e")
            }
        }, 300)

        Log.d("SilentAudio", "started and will pause after 300ms")
    }

    fun stop() {
        Log.d("SilentAudio", "stop")
        isActive = false
        try {
            audioTrack?.stop()
            audioTrack?.release()
        } catch (_: Exception) {}
        audioTrack = null
    }
}
