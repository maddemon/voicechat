import 'package:flutter/widgets.dart';

import '../domain/models/sound_alert_type.dart';
import '../services/sound_alert_service.dart';

class SoundAlertProvider extends ChangeNotifier with WidgetsBindingObserver {
  final SoundAlertService _soundAlertService;
  bool _isScreenOff = false;
  bool _soundAlertEnabled = true;

  SoundAlertProvider({required SoundAlertService soundAlertService})
      : _soundAlertService = soundAlertService {
    WidgetsBinding.instance.addObserver(this);
  }

  bool get isScreenOff => _isScreenOff;

  set soundAlertEnabled(bool value) {
    _soundAlertEnabled = value;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isScreenOff = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive;
    notifyListeners();
  }

  void onSoundTrigger(SoundAlertType type) {
    if (!_isScreenOff || !_soundAlertEnabled) return;
    _soundAlertService.play(type);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _soundAlertService.dispose();
    super.dispose();
  }
}
