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

  Future<void> updateInterruptDelay(int ms) async {
    final clamped = ms.clamp(100, 1000);
    _settings = _settings.copyWith(interruptDelayMs: clamped);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateAudioDetectionThreshold(double threshold) async {
    final clamped = threshold.clamp(0.0, 1.0);
    _settings = _settings.copyWith(audioDetectionThreshold: clamped);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateVadMinSilenceDuration(double value) async {
    final clamped = value.clamp(0.8, 3.0);
    _settings = _settings.copyWith(vadMinSilenceDuration: clamped);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateMaxRecordingDuration(int ms) async {
    final clamped = ms.clamp(10000, 120000);
    _settings = _settings.copyWith(maxRecordingDurationMs: clamped);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateAsrLanguage(String code) async {
    _settings = _settings.copyWith(asrLanguageCode: code);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateMultiLangEnabled(bool enabled) async {
    _settings = _settings.copyWith(asrMultiLangEnabled: enabled);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateSoundAlertEnabled(bool enabled) async {
    _settings = _settings.copyWith(soundAlertEnabled: enabled);
    await _persistSettings();
    notifyListeners();
  }

  Future<void> updateContextInjectionEnabled(bool enabled) async {
    _settings = _settings.copyWith(contextInjectionEnabled: enabled);
    await _persistSettings();
    notifyListeners();
  }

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
