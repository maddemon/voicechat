package com.zlj.voicechat_app

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.util.Log
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent

class VoiceChatAccessibilityService : AccessibilityService() {

    private var lastXiaoAiEventTime = 0L
    private val DEBOUNCE_MS = 1500L  // 1.5 秒防抖

    override fun onServiceConnected() {
        super.onServiceConnected()
        Log.d("A11yKey", "=== AccessibilityService CONNECTED ===")

        // 动态设置也能拦截 KeyEvent
        val info = AccessibilityServiceInfo().apply {
            eventTypes = AccessibilityEvent.TYPES_ALL_MASK
            feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
            flags = AccessibilityServiceInfo.FLAG_REQUEST_FILTER_KEY_EVENTS or
                    AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS
            notificationTimeout = 50
        }
        serviceInfo = info
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return

        val pkg = event.packageName?.toString() ?: return
        val now = System.currentTimeMillis()

        // 检测小爱同学窗口事件
        if (pkg == "com.miui.voiceassist") {
            if (now - lastXiaoAiEventTime < DEBOUNCE_MS) {
                Log.d("A11yKey", "XiaoAi event ignored (debounce)")
                return
            }
            lastXiaoAiEventTime = now

            val typeName = AccessibilityEvent.eventTypeToString(event.eventType)
            Log.d("A11yKey", "🎤 XiaoAi detected! type=$typeName class=${event.className}")

            // 触发录音开始事件（小爱只弹 toast，不关它，录音照样进行）
            VoiceChatEventBus.send("onButtonDown")
        }
    }

    private fun tryCloseXiaoAi() {
        try {
            performGlobalAction(GLOBAL_ACTION_BACK)
            Log.d("A11yKey", "Back pressed to dismiss XiaoAi")
        } catch (e: Exception) {
            Log.e("A11yKey", "Failed to dismiss XiaoAi: $e")
        }
    }

    override fun onInterrupt() {
        Log.d("A11yKey", "onInterrupt called")
    }

    override fun onKeyEvent(event: KeyEvent): Boolean {
        val actionName = when (event.action) {
            KeyEvent.ACTION_DOWN -> "DOWN"
            KeyEvent.ACTION_UP -> "UP"
            else -> "ACTION_${event.action}"
        }
        Log.d("A11yKey", "KEY keyCode=${event.keyCode} keyName=${KeyEvent.keyCodeToString(event.keyCode)} action=$actionName")

        when (event.keyCode) {
            KeyEvent.KEYCODE_HEADSETHOOK,
            KeyEvent.KEYCODE_MEDIA_PLAY,
            KeyEvent.KEYCODE_MEDIA_PAUSE,
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
            KeyEvent.KEYCODE_MEDIA_NEXT,
            KeyEvent.KEYCODE_MEDIA_PREVIOUS -> {
                when (event.action) {
                    KeyEvent.ACTION_DOWN -> {
                        Log.d("A11yKey", ">>> SENDING onButtonDown via A11y KeyEvent")
                        VoiceChatEventBus.send("onButtonDown")
                    }
                    KeyEvent.ACTION_UP -> {
                        Log.d("A11yKey", ">>> SENDING onButtonUp via A11y KeyEvent")
                        VoiceChatEventBus.send("onButtonUp")
                    }
                }
                return true
            }
        }
        return super.onKeyEvent(event)
    }
}
