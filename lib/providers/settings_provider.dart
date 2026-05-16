import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/models/settings.dart';
import '../services/llm_service.dart';
import '../utils/constants.dart';

class SettingsProvider extends ChangeNotifier {
  AppSettings _settings = AppSettings();
  LlmService? _llmService;

  AppSettings get settings => _settings;
  LlmService? get llmService => _llmService;
  String get apiKey => _settings.deepseekApiKey;
  bool get hasApiKey => _settings.deepseekApiKey.isNotEmpty;

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final apiKey = prefs.getString(AppConstants.prefsKeyApiKey) ?? '';
    _settings = AppSettings(deepseekApiKey: apiKey);
    _initLlmService();
    notifyListeners();
  }

  void _initLlmService() {
    if (_settings.deepseekApiKey.isNotEmpty) {
      _llmService = LlmService(apiKey: _settings.deepseekApiKey);
    } else {
      _llmService = null;
    }
  }

  Future<void> setApiKey(String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.prefsKeyApiKey, apiKey);
    _settings = _settings.copyWith(deepseekApiKey: apiKey);
    _initLlmService();
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings newSettings) async {
    _settings = newSettings;
    _initLlmService();
    notifyListeners();
  }
}