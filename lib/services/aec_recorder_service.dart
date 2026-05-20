import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AecRecorderService {
  static const _methodChannel = MethodChannel('com.zlj.voicechat/aec_recorder');
  static const _eventChannel = EventChannel('com.zlj.voicechat/aec_audio');

  StreamSubscription? _audioSubscription;
  bool _isRecording = false;
  bool _aecEnabled = false;

  bool get isRecording => _isRecording;
  bool get aecEnabled => _aecEnabled;

  Future<bool> start(void Function(Int16List samples)? onAudioData) async {
    if (_isRecording) return true;

    try {
      _audioSubscription = _eventChannel
          .receiveBroadcastStream()
          .map((event) {
            final bytes = event as Uint8List;
            final samples = Int16List(bytes.length ~/ 2);
            final data = ByteData.sublistView(bytes);
            for (var i = 0; i < samples.length; i++) {
              samples[i] = data.getInt16(i * 2, Endian.little);
            }
            return samples;
          })
          .listen((samples) {
            onAudioData?.call(samples);
          });

      final result = await _methodChannel.invokeMethod<bool>('start');
      _isRecording = true;
      _aecEnabled = result == true;
      debugPrint('AEC 录音启动，AEC=${_aecEnabled ? "已启用" : "未启用"}');
      return _aecEnabled;
    } catch (e) {
      debugPrint('AEC 录音启动失败: $e');
      return false;
    }
  }

  Future<void> stop() async {
    if (!_isRecording) return;

    _audioSubscription?.cancel();
    _audioSubscription = null;

    try {
      await _methodChannel.invokeMethod('stop');
    } catch (_) {}
    _isRecording = false;
    debugPrint('AEC 录音停止');
  }

  void dispose() {
    _audioSubscription?.cancel();
    _audioSubscription = null;
    _isRecording = false;
  }
}
