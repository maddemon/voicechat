import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class VoiceChatServiceProvider extends ChangeNotifier {
  static const _serviceChannel = MethodChannel('com.zlj.voicechat/service');
  static const _buttonEventChannel =
      EventChannel('com.zlj.voicechat/mediabutton');

  bool _isServiceRunning = false;
  bool _isButtonDown = false;
  bool _isInConversationMode = false;
  bool _isToggling = false;
  StreamSubscription? _eventSubscription;

  VoidCallback? onConversationModeEnter;
  VoidCallback? onConversationModeExit;
  VoidCallback? onToggleComplete;

  bool get isServiceRunning => _isServiceRunning;
  bool get isButtonDown => _isButtonDown;
  bool get isInConversationMode => _isInConversationMode;

  void _onButtonDown() {
    if (_isToggling) {
      debugPrint('[VoiceChatService] 忽略重复按键，上一次切换尚未完成');
      return;
    }

    _isButtonDown = true;
    _isToggling = true;
    debugPrint('[VoiceChatService] 蓝牙按键按下');

    if (_isInConversationMode) {
      _isInConversationMode = false;
      notifyListeners();
      debugPrint('[VoiceChatService] 蓝牙按键: 退出对话模式');
      onConversationModeExit?.call();
      _isToggling = false;
    } else {
      _isInConversationMode = true;
      notifyListeners();
      debugPrint('[VoiceChatService] 蓝牙按键: 进入对话模式');
      onConversationModeEnter?.call();
      _isToggling = false;
    }
  }

  void _onButtonUp() {
    _isButtonDown = false;
    notifyListeners();
  }

  void clearConversationMode() {
    _isInConversationMode = false;
    notifyListeners();
  }

  Future<void> init() async {
    _eventSubscription =
        _buttonEventChannel.receiveBroadcastStream().listen((event) {
      debugPrint('EventChannel received: $event');
      if (event == 'onButtonDown') {
        _onButtonDown();
      } else if (event == 'onButtonUp') {
        _onButtonUp();
      }
    });
    await startService();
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
