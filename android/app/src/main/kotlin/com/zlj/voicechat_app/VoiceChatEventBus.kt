package com.zlj.voicechat_app

import io.flutter.plugin.common.EventChannel

object VoiceChatEventBus {
    var eventSink: EventChannel.EventSink? = null

    fun send(event: String) {
        eventSink?.success(event)
    }
}