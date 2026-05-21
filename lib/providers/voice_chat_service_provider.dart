import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class VoiceChatServiceProvider extends ChangeNotifier {
  static const _serviceChannel = MethodChannel('com.zlj.voicechat/service');
  static const _buttonEventChannel =
      EventChannel('com.zlj.voicechat/mediabutton');

  static const _longPressDuration = Duration(milliseconds: 600);

  bool _isServiceRunning = false;
  bool _isButtonDown = false;
  bool _isInConversationMode = false;
  bool _isLongPressed = false;
  Timer? _longPressTimer;
  StreamSubscription? _eventSubscription;

  VoidCallback? onConversationModeEnter;
  VoidCallback? onConversationModeExit;
  VoidCallback? onToggleComplete;
  VoidCallback? onLongPress;

  bool get isServiceRunning => _isServiceRunning;
  bool get isButtonDown => _isButtonDown;
  bool get isInConversationMode => _isInConversationMode;

  void _onButtonDown() {
    if (_longPressTimer != null) {
      debugPrint('[VoiceChatService] 忽略重复按键，Timer尚在运行');
      return;
    }

    _isButtonDown = true;
    _isLongPressed = false;
    notifyListeners();
    debugPrint('[VoiceChatService] 蓝牙按键按下');

    _longPressTimer = Timer(_longPressDuration, () {
      _isLongPressed = true;
      _longPressTimer = null;
      debugPrint('[VoiceChatService] 长按触发');
      onLongPress?.call();
    });
  }

  void _onButtonUp() {
    _isButtonDown = false;

    if (_isLongPressed) {
      _isLongPressed = false;
      notifyListeners();
      debugPrint('[VoiceChatService] 蓝牙按键松开（长按已触发，忽略toggle）');
      return;
    }

    if (_longPressTimer != null) {
      _longPressTimer!.cancel();
      _longPressTimer = null;
      debugPrint('[VoiceChatService] 蓝牙按键：短按toggle');
      _toggleConversationMode();
    }

    notifyListeners();
  }

  void _toggleConversationMode() {
    if (_isInConversationMode) {
      _isInConversationMode = false;
      debugPrint('[VoiceChatService] 退出对话模式');
      onConversationModeExit?.call();
    } else {
      _isInConversationMode = true;
      debugPrint('[VoiceChatService] 进入对话模式');
      onConversationModeEnter?.call();
    }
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
    _longPressTimer?.cancel();
    _eventSubscription?.cancel();
    super.dispose();
  }
}
