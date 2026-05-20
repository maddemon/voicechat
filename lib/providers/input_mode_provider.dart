import 'package:flutter/foundation.dart';

import '../domain/models/input_mode.dart';

class InputModeProvider extends ChangeNotifier {
  InputMode _currentMode = InputMode.keyboard;
  bool _isSwitchAnimating = false;

  InputMode get currentMode => _currentMode;
  bool get isSwitchAnimating => _isSwitchAnimating;
  bool get isVoiceMode => _currentMode == InputMode.voice;
  bool get isKeyboardMode => _currentMode == InputMode.keyboard;

  Future<void> switchToVoice() async {
    if (_currentMode == InputMode.voice || _isSwitchAnimating) return;
    _isSwitchAnimating = true;
    notifyListeners();

    try {
      _currentMode = InputMode.voice;
      notifyListeners();
    } catch (e) {
      debugPrint('[InputMode] 切换到语音模式失败: $e');
    } finally {
      _isSwitchAnimating = false;
      notifyListeners();
    }
  }

  Future<void> switchToKeyboard() async {
    if (_currentMode == InputMode.keyboard || _isSwitchAnimating) return;
    _isSwitchAnimating = true;
    notifyListeners();

    try {
      _currentMode = InputMode.keyboard;
      notifyListeners();
    } catch (e) {
      debugPrint('[InputMode] 切换到键盘模式失败: $e');
    } finally {
      _isSwitchAnimating = false;
      notifyListeners();
    }
  }

  Future<void> toggle() async {
    if (_isSwitchAnimating) return;
    if (_currentMode == InputMode.keyboard) {
      await switchToVoice();
    } else {
      await switchToKeyboard();
    }
  }
}
