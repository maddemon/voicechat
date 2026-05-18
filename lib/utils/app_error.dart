/// 应用错误码定义
class AppErrorCode {
  AppErrorCode._();

  // ==================== 通用错误 ====================
  static const String unknown = 'UNKNOWN_ERROR';
  static const String networkError = 'NETWORK_ERROR';
  static const String timeout = 'TIMEOUT';
  static const String configMissing = 'CONFIG_MISSING';

  // ==================== ASR 错误 ====================
  static const String asrNotConfigured = 'ASR_NOT_CONFIGURED';
  static const String asrAudioFileNotFound = 'ASR_AUDIO_FILE_NOT_FOUND';
  static const String asrResponseFormatError = 'ASR_RESPONSE_FORMAT_ERROR';
  static const String asrRecognizeFailed = 'ASR_RECOGNIZE_FAILED';

  // ==================== LLM 错误 ====================
  static const String llmNotConfigured = 'LLM_NOT_CONFIGURED';
  static const String llmApiKeyMissing = 'LLM_API_KEY_MISSING';
  static const String llmResponseError = 'LLM_RESPONSE_ERROR';
  static const String llmStreamError = 'LLM_STREAM_ERROR';

  // ==================== TTS 错误 ====================
  static const String ttsNotConfigured = 'TTS_NOT_CONFIGURED';
  static const String ttsSynthesisFailed = 'TTS_SYNTHESIS_FAILED';

  // ==================== 数据库错误 ====================
  static const String dbOperationFailed = 'DB_OPERATION_FAILED';
  static const String dbRecordNotFound = 'DB_RECORD_NOT_FOUND';

  // ==================== 搜索错误 ====================
  static const String searchNotConfigured = 'SEARCH_NOT_CONFIGURED';
  static const String searchFailed = 'SEARCH_FAILED';
}

/// 应用异常类 - 统一错误格式
class AppException implements Exception {
  final String code;
  final String message;
  final dynamic originalError;
  final StackTrace? stackTrace;

  AppException({
    required this.code,
    required this.message,
    this.originalError,
    this.stackTrace,
  });

  @override
  String toString() {
    return 'AppException($code): $message';
  }

  /// 获取用户友好的错误提示
  String get userMessage {
    switch (code) {
      case AppErrorCode.networkError:
        return '网络连接已断开，请检查网络设置';
      case AppErrorCode.timeout:
        return '请求超时，请稍后重试';
      case AppErrorCode.llmApiKeyMissing:
      case AppErrorCode.asrNotConfigured:
        return '请先在设置中配置 API Key';
      case AppErrorCode.asrAudioFileNotFound:
        return '音频文件不存在';
      case AppErrorCode.dbOperationFailed:
        return '数据操作失败，请重试';
      default:
        return '操作失败：$message';
    }
  }
}
