package com.zlj.voicechat_app

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class NativeTtsService(private val context: Context) {
    private var tts: TextToSpeech? = null
    private var isReady = false
    private var channel: MethodChannel? = null
    private var speechRate = 1.0f
    private var pendingSpeak: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    fun setup(flutterEngine: FlutterEngine) {
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.zlj.voicechat/tts")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "init" -> {
                    if (isReady) {
                        result.success(true)
                    } else {
                        initTts(result)
                    }
                }
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    speak(text, result)
                }
                "stop" -> {
                    stop()
                    result.success(null)
                }
                "setSpeed" -> {
                    val newRate = (call.argument<Double>("speed") ?: 1.0).toFloat()
                    if (newRate != speechRate) {
                        speechRate = newRate
                        tts?.setSpeechRate(speechRate)
                        Log.d("NativeTts", "setSpeed=$speechRate")
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun initTts(result: MethodChannel.Result) {
        if (tts != null) {
            if (isReady) {
                result.success(true)
                return
            }
            result.success(false)
            return
        }

        val capturedResult = result
        val appContext = context.applicationContext

        val pm = appContext.packageManager
        val knownEngines = listOf(
            "com.google.android.tts",
            "com.xiaomi.mibrain.speech",
            "com.iflytek.speechcloud",
            "com.samsung.SMT",
            "com.huawei.hiai",
            "com.baidu.BaiduMap", 
        )
        var engineToUse: String? = null
        for (engine in knownEngines) {
            try {
                pm.getPackageInfo(engine, 0)
                Log.d("NativeTts", "Found installed engine: $engine")
                engineToUse = engine
                break
            } catch (_: Exception) {}
        }

        val secureEngine = android.provider.Settings.Secure.getString(appContext.contentResolver, "tts_default_engine")
        if (!secureEngine.isNullOrEmpty()) {
            Log.d("NativeTts", "Secure setting engine: $secureEngine")
            engineToUse = secureEngine
        }

        Log.d("NativeTts", "Using TTS engine: $engineToUse")

        tts = TextToSpeech(appContext, { status ->
            Log.d("NativeTts", "onInit status=$status engine=$engineToUse")
            if (status == TextToSpeech.SUCCESS) {
                val availableLangs = tts?.availableLanguages
                Log.d("NativeTts", "Available languages count: ${availableLangs?.size ?: 0}")

                var langResult = tts?.setLanguage(Locale.SIMPLIFIED_CHINESE)
                Log.d("NativeTts", "setLanguage(Locale.SIMPLIFIED_CHINESE) result=$langResult")

                if (langResult == TextToSpeech.LANG_MISSING_DATA || langResult == TextToSpeech.LANG_NOT_SUPPORTED) {
                    langResult = tts?.setLanguage(Locale.CHINESE)
                    Log.d("NativeTts", "setLanguage(Locale.CHINESE) result=$langResult")
                }

                if (langResult == TextToSpeech.LANG_MISSING_DATA || langResult == TextToSpeech.LANG_NOT_SUPPORTED) {
                    for (locale in listOf(Locale.US, Locale.ENGLISH, Locale.getDefault())) {
                        langResult = tts?.setLanguage(locale)
                        Log.d("NativeTts", "setLanguage($locale) result=$langResult")
                        if (langResult != TextToSpeech.LANG_MISSING_DATA && langResult != TextToSpeech.LANG_NOT_SUPPORTED) break
                    }
                }

                tts?.setSpeechRate(speechRate)
                tts?.setPitch(1.0f)

                tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {
                        Log.d("NativeTts", "onStart: $utteranceId")
                        mainHandler.post { channel?.invokeMethod("onStart", null) }
                    }

                    override fun onDone(utteranceId: String?) {
                        Log.d("NativeTts", "onDone: $utteranceId")
                        mainHandler.post { channel?.invokeMethod("onComplete", null) }
                    }

                    override fun onError(utteranceId: String?) {
                        Log.d("NativeTts", "onError: $utteranceId")
                        mainHandler.post { channel?.invokeMethod("onError", "Utterance error") }
                    }
                })

                isReady = true
                capturedResult.success(true)

                pendingSpeak?.let {
                    Log.d("NativeTts", "Speaking pending text")
                    doSpeak(it)
                    pendingSpeak = null
                }
            } else {
                Log.e("NativeTts", "TTS init failed with status=$status, will retry with null engine")
                tts?.shutdown()
                tts = null

                if (engineToUse != null) {
                    engineToUse = null
                    tts = TextToSpeech(appContext, { retryStatus ->
                        Log.d("NativeTts", "Retry onInit status=$retryStatus with null engine")
                        if (retryStatus == TextToSpeech.SUCCESS) {
                            tts?.setLanguage(Locale.SIMPLIFIED_CHINESE)
                            tts?.setSpeechRate(speechRate)
                            tts?.setPitch(1.0f)
                            setupUtteranceListener()
                            isReady = true
                            capturedResult.success(true)
                            pendingSpeak?.let { doSpeak(it); pendingSpeak = null }
                        } else {
                            capturedResult.success(false)
                        }
                    }, null)
                } else {
                    capturedResult.success(false)
                }
            }
        }, engineToUse)
    }

    private fun setupUtteranceListener() {
        tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {
                Log.d("NativeTts", "onStart: $utteranceId")
                mainHandler.post { channel?.invokeMethod("onStart", null) }
            }
            override fun onDone(utteranceId: String?) {
                Log.d("NativeTts", "onDone: $utteranceId")
                mainHandler.post { channel?.invokeMethod("onComplete", null) }
            }
            override fun onError(utteranceId: String?) {
                Log.d("NativeTts", "onError: $utteranceId")
                mainHandler.post { channel?.invokeMethod("onError", "Utterance error") }
            }
        })
    }

    private fun speak(text: String, result: MethodChannel.Result) {
        if (!isReady || tts == null) {
            pendingSpeak = text
            result.success(null)
            return
        }
        doSpeak(text)
        result.success(null)
    }

    private fun doSpeak(text: String) {
        tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "voicechat_${System.currentTimeMillis()}")
    }

    fun stop() {
        tts?.stop()
    }

    fun dispose() {
        tts?.stop()
        tts?.shutdown()
        tts = null
        isReady = false
        channel = null
    }
}
