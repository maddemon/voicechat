import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class VoiceChatServiceProvider extends ChangeNotifier {
  static const _serviceChannel = MethodChannel('com.zlj.voicechat/service');
  static const _buttonEventChannel = EventChannel('com.zlj.voicechat/mediabutton');

  bool _isServiceRunning = false;
  bool _isButtonDown = false;
  bool _isBluetoothRecording = false;
  StreamSubscription? _eventSubscription;

  VoidCallback? onBluetoothRecordingStart;
  VoidCallback? onBluetoothRecordingEnd;

  bool get isServiceRunning => _isServiceRunning;
  bool get isButtonDown => _isButtonDown;
  bool get isBluetoothRecording => _isBluetoothRecording;

  void _onButtonDown() {
    _isButtonDown = true;
    _isBluetoothRecording = true;
    notifyListeners();
    onBluetoothRecordingStart?.call();
  }

  void _onButtonUp() {
    _isButtonDown = false;
    notifyListeners();
    onBluetoothRecordingEnd?.call();
  }

  void clearBluetoothRecording() {
    _isBluetoothRecording = false;
    notifyListeners();
  }

  Future<void> init() async {
    _eventSubscription = _buttonEventChannel
        .receiveBroadcastStream()
        .listen((event) {
          if (event == 'onButtonDown') {
            _onButtonDown();
          } else if (event == 'onButtonUp') {
            _onButtonUp();
          }
        });
  }

  Future<void> startService() async {
    try {
      await _serviceChannel.invokeMethod('startService');
      _isServiceRunning = true;
      notifyListeners();
    } catch (e) {
      debugPrint('启动 Service 失败: $e');
    }
  }

  Future<void> stopService() async {
    try {
      await _serviceChannel.invokeMethod('stopService');
      _isServiceRunning = false;
      notifyListeners();
    } catch (e) {
      debugPrint('停止 Service 失败: $e');
    }
  }

  @override
  void dispose() {
    _eventSubscription?.cancel();
    super.dispose();
  }
}