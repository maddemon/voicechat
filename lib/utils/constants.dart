/// 应用常量类
/// 
/// 注意：新代码应使用 [AppConfig] 类来获取配置值。
/// 此类保留是为了向后兼容。
class AppConstants {
  AppConstants._();

  static const String appName = 'VoiceChat';
  
  /// @deprecated 使用 AppConfig.defaultModel
  static const String defaultModel = 'deepseek-v4-flash';
  
  /// @deprecated 使用 AppConfig.deepseekBaseUrl
  static const String deepseekBaseUrl = 'https://api.deepseek.com';

  static const String prefsKeyApiKey = 'deepseek_api_key';
  static const String prefsKeySettings = 'app_settings';

  /// @deprecated 使用 AppConfig.maxHistoryLength
  static const int maxHistoryLength = 20;
  
  /// @deprecated 使用 AppConfig.maxMessagesPerPage
  static const int maxMessagesPerPage = 50;
}