package com.zlj.voicechat_app

import android.accessibilityservice.AccessibilityService
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent

class VoiceChatAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}

    override fun onInterrupt() {}

    override fun onKeyEvent(event: KeyEvent): Boolean {
        when (event.keyCode) {
            KeyEvent.KEYCODE_HEADSETHOOK,
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> {
                when (event.action) {
                    KeyEvent.ACTION_DOWN -> VoiceChatEventBus.send("onButtonDown")
                    KeyEvent.ACTION_UP -> VoiceChatEventBus.send("onButtonUp")
                }
                return true
            }
        }
        return super.onKeyEvent(event)
    }
}