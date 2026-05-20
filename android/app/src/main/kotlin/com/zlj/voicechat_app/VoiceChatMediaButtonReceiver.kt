package com.zlj.voicechat_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import android.view.KeyEvent

class VoiceChatMediaButtonReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (Intent.ACTION_MEDIA_BUTTON != intent.action) return

        val keyEvent = intent.getParcelableExtra<KeyEvent>(Intent.EXTRA_KEY_EVENT) ?: run {
            Log.d("MediaButton", "VoiceChatMBR onReceive: no KeyEvent")
            return
        }

        val actionName = when (keyEvent.action) {
            KeyEvent.ACTION_DOWN -> "DOWN"
            KeyEvent.ACTION_UP -> "UP"
            else -> "ACTION_${keyEvent.action}"
        }
        Log.d("MediaButton", "VoiceChatMBR keyCode=${keyEvent.keyCode} keyName=${KeyEvent.keyCodeToString(keyEvent.keyCode)} action=$actionName")

        when (keyEvent.keyCode) {
            KeyEvent.KEYCODE_HEADSETHOOK,
            KeyEvent.KEYCODE_MEDIA_PLAY,
            KeyEvent.KEYCODE_MEDIA_PAUSE,
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
            KeyEvent.KEYCODE_MEDIA_NEXT,
            KeyEvent.KEYCODE_MEDIA_PREVIOUS -> {
                when (keyEvent.action) {
                    KeyEvent.ACTION_DOWN -> {
                        Log.d("MediaButton", ">>> SENDING onButtonDown via MBR")
                        VoiceChatEventBus.send("onButtonDown")
                    }
                    KeyEvent.ACTION_UP -> {
                        Log.d("MediaButton", ">>> SENDING onButtonUp via MBR")
                        VoiceChatEventBus.send("onButtonUp")
                    }
                }
                if (isOrderedBroadcast) abortBroadcast()
            }
        }
    }
}
