import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../domain/models/settings.dart';
import '../utils/constants.dart';

class SettingsProvider extends ChangeNotifier {
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  AppSettings _settings = AppSettings();

  AppSettings get settings => _settings;
  String get apiKey => _settings.deepseekApiKey;
  bool get hasApiKey => _settings.deepseekApiKey.isNotEmpty;
  bool get hasXunfeiCredentials =>
      _settings.xunfeiAppId.isNotEmpty &&
      _settings.xunfeiApiKey.isNotEmpty &&
      _settings.xunfeiApiSecret.isNotEmpty;

  Future<void> loadSettings() async {
    try {
      final json = await _secureStorage.read(key: AppConstants.prefsKeySettings);
      if (json != null && json.isNotEmpty) {
        final map = jsonDecode(json) as Map<String, dynamic>;
        _settings = AppSettings.fromMap(
          map.map((k, v) => MapEntry(k, v.toString())),
        );
      }
    } catch (_) {
      _settings = AppSettings();
    }
    notifyListeners();
  }

  Future<void> setApiKey(String apiKey) async {
    _settings = _settings.copyWith(deepseekApiKey: apiKey);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateDeepThinkingEnabled(bool enabled) async {
    _settings = _settings.copyWith(deepThinkingEnabled: enabled);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings newSettings) async {
    _settings = newSettings;
    await _persistSettings();
    notifyListeners();
  }

  Future<void> _persistSettings() async {
    await _secureStorage.write(
      key: AppConstants.prefsKeySettings,
      value: jsonEncode(_settings.toMap()),
    );
  }
}
