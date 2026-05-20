package com.zlj.voicechat_app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val SERVICE_CHANNEL = "com.zlj.voicechat/service"
    private val BUTTON_EVENT_CHANNEL = "com.zlj.voicechat/mediabutton"

    private var nativeTts: NativeTtsService? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        nativeTts = NativeTtsService(this)
        nativeTts?.setup(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SERVICE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "startService" -> {
                    val intent = Intent(this, VoiceChatService::class.java)
                    startForegroundService(intent)
                    result.success(true)
                }
                "stopService" -> {
                    val intent = Intent(this, VoiceChatService::class.java)
                    stopService(intent)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, BUTTON_EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    VoiceChatEventBus.eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    VoiceChatEventBus.eventSink = null
                }
            }
        )
    }

    override fun onDestroy() {
        nativeTts?.dispose()
        super.onDestroy()
    }
}
