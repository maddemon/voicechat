class AppConstants {
  AppConstants._();

  static const String appName = 'VoiceChat';
  static const String defaultModel = 'deepseek-chat';
  static const String deepseekBaseUrl = 'https://api.deepseek.com/v1';

  static const String prefsKeyApiKey = 'deepseek_api_key';
  static const String prefsKeySettings = 'app_settings';

  static const int maxHistoryLength = 20;
  static const int maxMessagesPerPage = 50;
}