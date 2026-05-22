package com.zlj.voicechat_app

import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.NoiseSuppressor
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread

class AecAudioRecorder {
    private val SAMPLE_RATE = 16000
    private val CHANNEL_CONFIG = AudioFormat.CHANNEL_IN_MONO
    private val AUDIO_FORMAT = AudioFormat.ENCODING_PCM_16BIT

    private var audioRecord: AudioRecord? = null
    private var isRecording = false
    private var recordingThread: Thread? = null
    private var eventSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var aec: AcousticEchoCanceler? = null
    private var ns: NoiseSuppressor? = null

    private val bufferSize: Int = AudioRecord.getMinBufferSize(
        SAMPLE_RATE, CHANNEL_CONFIG, AUDIO_FORMAT
    )

    fun start(eventSink: EventChannel.EventSink?, result: MethodChannel.Result) {
        if (isRecording) {
            result.success(true)
            return
        }

        this.eventSink = eventSink

        try {
            audioRecord = AudioRecord(
                MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                SAMPLE_RATE,
                CHANNEL_CONFIG,
                AUDIO_FORMAT,
                bufferSize * 2
            )

            if (audioRecord?.state != AudioRecord.STATE_INITIALIZED) {
                audioRecord?.release()
                result.error("AEC_ERROR", "AudioRecord 初始化失败", null)
                return
            }

            val aecEnabled = tryAttachAecNs()

            audioRecord?.startRecording()
            isRecording = true

            recordingThread = thread(start = true, name = "AecAudioRecorder") {
                val buffer = ShortArray(bufferSize / 2)
                while (isRecording) {
                    val readCount = audioRecord?.read(buffer, 0, buffer.size) ?: 0
                    if (readCount > 0) {
                        val byteBuffer = ByteBuffer.allocate(readCount * 2)
                        byteBuffer.order(ByteOrder.LITTLE_ENDIAN)
                        for (i in 0 until readCount) {
                            byteBuffer.putShort(buffer[i])
                        }
                        val bytes = byteBuffer.array()
                        val sink = eventSink
                        if (sink != null) {
                            mainHandler.post {
                                sink.success(bytes)
                            }
                        }
                    }
                }
            }

            result.success(aecEnabled)
        } catch (e: Exception) {
            result.error("AEC_ERROR", "Failed to start AEC recorder: ${e.message}", null)
        }
    }

    private fun tryAttachAecNs(): Boolean {
        var attached = false
        try {
            val sessionId = audioRecord?.audioSessionId ?: return false
            if (AcousticEchoCanceler.isAvailable()) {
                aec = AcousticEchoCanceler.create(sessionId)
                aec?.enabled = true
                attached = true
            }
            if (NoiseSuppressor.isAvailable()) {
                ns = NoiseSuppressor.create(sessionId)
                ns?.enabled = true
                attached = true
            }
        } catch (e: Exception) {
            aec?.release()
            aec = null
            ns?.release()
            ns = null
        }
        return attached
    }

    fun stop(result: MethodChannel.Result) {
        isRecording = false
        try {
            recordingThread?.join(1000)
        } catch (_: Exception) {}
        recordingThread = null

        try { aec?.release() } catch (_: Exception) {}
        aec = null
        try { ns?.release() } catch (_: Exception) {}
        ns = null

        try {
            audioRecord?.stop()
            audioRecord?.release()
        } catch (_: Exception) {}
        audioRecord = null
        eventSink = null

        result.success(true)
    }

    fun dispose() {
        isRecording = false
        try {
            recordingThread?.join(1000)
        } catch (_: Exception) {}
        try { aec?.release() } catch (_: Exception) {}
        try { ns?.release() } catch (_: Exception) {}
        try {
            audioRecord?.stop()
            audioRecord?.release()
        } catch (_: Exception) {}
        audioRecord = null
        eventSink = null
    }
}
