import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class TtsService {
  static const _channel = MethodChannel('com.zlj.voicechat/tts');
  bool _isSpeaking = false;
  bool _isReady = false;

  void Function()? onStart;
  void Function()? onComplete;
  void Function(String error)? onError;

  bool get isSpeaking => _isSpeaking;

  Future<bool> _ensureInitialized() async {
    if (_isReady) return true;

    try {
      _channel.setMethodCallHandler((call) {
        switch (call.method) {
          case 'onStart':
            _isSpeaking = true;
            onStart?.call();
            break;
          case 'onComplete':
            _isSpeaking = false;
            onComplete?.call();
            break;
          case 'onError':
            _isSpeaking = false;
            onError?.call(call.arguments as String? ?? '');
            break;
        }
        return Future.value(null);
      });

      final ready = await _channel.invokeMethod<bool>('init');
      _isReady = ready == true;
      debugPrint('TTS native init result: $ready');
      return _isReady;
    } catch (e) {
      debugPrint('TTS init error: $e');
      return false;
    }
  }

  Future<void> speak(String text) async {
    if (text.isEmpty) return;

    if (!_isReady) {
      var ready = await _ensureInitialized();
      if (!ready) {
        await Future.delayed(const Duration(seconds: 1));
        _isReady = false;
        ready = await _ensureInitialized();
        if (!ready) {
          debugPrint('TTS not ready after retry');
          return;
        }
      }
    }

    _isSpeaking = true;
    try {
      await _channel.invokeMethod('speak', {'text': text});
    } catch (e) {
      debugPrint('TTS speak error: $e');
      _isSpeaking = false;
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {}
    _isSpeaking = false;
  }

  Future<void> setSpeed(double speed) async {
    try {
      await _channel.invokeMethod('setSpeed', {'speed': speed});
    } catch (_) {}
  }
}
