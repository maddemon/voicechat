import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../domain/models/settings.dart';
import '../utils/constants.dart';

class SettingsProvider extends ChangeNotifier {
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  AppSettings _settings = AppSettings();
  VoidCallback? onEmbeddingConfigChanged;

  AppSettings get settings => _settings;
  String get apiKey => _settings.deepseekApiKey;
  bool get hasApiKey => _settings.deepseekApiKey.isNotEmpty;
  bool get hasXunfeiCredentials =>
      _settings.xunfeiAppId.isNotEmpty &&
      _settings.xunfeiApiKey.isNotEmpty &&
      _settings.xunfeiApiSecret.isNotEmpty;

  Future<void> loadSettings() async {
    try {
      final json =
          await _secureStorage.read(key: AppConstants.prefsKeySettings);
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

  Future<void> _updateField(AppSettings newSettings) async {
    _settings = newSettings;
    await _persistSettings();
    notifyListeners();
  }

  Future<void> setApiKey(String apiKey) async =>
      _updateField(_settings.copyWith(deepseekApiKey: apiKey));

  Future<void> updateDeepThinkingEnabled(bool enabled) async =>
      _updateField(_settings.copyWith(deepThinkingEnabled: enabled));

  Future<void> updateInterruptDelay(int ms) async =>
      _updateField(_settings.copyWith(interruptDelayMs: ms.clamp(100, 1000)));

  Future<void> updateAudioDetectionThreshold(double threshold) async =>
      _updateField(
        _settings.copyWith(audioDetectionThreshold: threshold.clamp(0.0, 1.0)),
      );

  Future<void> updateVadMinSilenceDuration(double value) async => _updateField(
        _settings.copyWith(vadMinSilenceDuration: value.clamp(0.8, 3.0)),
      );

  Future<void> updateMaxRecordingDuration(int ms) async => _updateField(
        _settings.copyWith(maxRecordingDurationMs: ms.clamp(10000, 120000)),
      );

  Future<void> updateAsrLanguage(String code) async =>
      _updateField(_settings.copyWith(asrLanguageCode: code));

  Future<void> updateMultiLangEnabled(bool enabled) async =>
      _updateField(_settings.copyWith(asrMultiLangEnabled: enabled));

  Future<void> updateSoundAlertEnabled(bool enabled) async =>
      _updateField(_settings.copyWith(soundAlertEnabled: enabled));

  Future<void> updateContextInjectionEnabled(bool enabled) async =>
      _updateField(_settings.copyWith(contextInjectionEnabled: enabled));

  Future<void> updateEmbeddingConfig({
    required String baseUrl,
    required String apiKey,
    required String model,
    required String endpoint,
  }) async {
    _settings = _settings.copyWith(
      embeddingBaseUrl: baseUrl,
      embeddingApiKey: apiKey,
      embeddingModel: model,
      embeddingEndpoint: endpoint,
    );
    await _persistSettings();
    onEmbeddingConfigChanged?.call();
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings newSettings) async =>
      _updateField(newSettings);

  Future<void> _persistSettings() async {
    await _secureStorage.write(
      key: AppConstants.prefsKeySettings,
      value: jsonEncode(_settings.toMap()),
    );
  }
}
