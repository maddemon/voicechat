package com.zlj.voicechat_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat

class VoiceChatService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var mediaSession: VoiceChatMediaSession? = null
    private var silentAudio: SilentAudioPlayer? = null

    override fun onCreate() {
        super.onCreate()
        Log.d("VoiceChatService", "onCreate")
        createNotificationChannel()
        mediaSession = VoiceChatMediaSession(this)
        mediaSession?.setEventCallback { event ->
            VoiceChatEventBus.send(event)
        }
        silentAudio = SilentAudioPlayer()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d("VoiceChatService", "onStartCommand")

        mediaSession?.activate()
        silentAudio?.start()

        startForeground(NOTIFICATION_ID, buildNotification())
        acquireWakeLock()

        return START_STICKY
    }

    override fun onDestroy() {
        Log.d("VoiceChatService", "onDestroy - restarting service")
        silentAudio?.stop()
        mediaSession?.deactivate()
        releaseWakeLock()
        stopForeground(STOP_FOREGROUND_REMOVE)

        val restartIntent = Intent(this, VoiceChatService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(restartIntent)
        } else {
            startService(restartIntent)
        }

        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun acquireWakeLock() {
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "VoiceChat::RecordingLock"
        )
        wakeLock?.acquire()
    }

    private fun releaseWakeLock() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID, "心旅服务",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "保持心旅在后台运行"
                setShowBadge(false)
            }
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.createNotificationChannel(channel)
        }
    }

    private fun buildNotification() = NotificationCompat.Builder(this, CHANNEL_ID)
        .setContentTitle("心旅途语音助手")
        .setContentText("蓝牙对话模式运行中")
        .setSmallIcon(android.R.drawable.ic_media_play)
        .setOngoing(true)
        .setShowWhen(false)
        .apply {
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
            if (launchIntent != null) {
                val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                } else {
                    PendingIntent.FLAG_UPDATE_CURRENT
                }
                setContentIntent(PendingIntent.getActivity(this@VoiceChatService, 0, launchIntent, pendingFlags))
            }

            val token = mediaSession?.sessionToken
            if (token != null) {
                setStyle(
                    androidx.media.app.NotificationCompat.MediaStyle()
                        .setMediaSession(token)
                )
            }
        }
        .build()

    companion object {
        private const val CHANNEL_ID = "voice_chat_service"
        private const val NOTIFICATION_ID = 1001
    }
}
