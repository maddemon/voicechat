package com.zlj.voicechat_app

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.util.Log

class SilentAudioPlayer {
    private var audioTrack: AudioTrack? = null
    @Volatile
    private var isPlaying = false
    private var thread: Thread? = null

    fun start() {
        if (isPlaying) return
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
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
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

        audioTrack?.play()
        isPlaying = true

        val silence = ShortArray(minBufferSize / 2)
        thread = Thread({
            while (isPlaying) {
                val result = audioTrack?.write(silence, 0, silence.size)
                if (result != null && result < 0) {
                    Log.e("SilentAudio", "write error: $result")
                    break
                }
            }
            Log.d("SilentAudio", "silence thread exiting")
        }, "SilentAudioThread")
        thread?.start()
    }

    fun stop() {
        Log.d("SilentAudio", "stop")
        isPlaying = false
        try {
            thread?.join(1000)
        } catch (_: InterruptedException) {}
        thread = null
        try {
            audioTrack?.stop()
            audioTrack?.release()
        } catch (_: Exception) {}
        audioTrack = null
    }
}
