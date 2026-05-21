import 'package:flutter/foundation.dart';

/// 应用配置类 - 集中管理所有配置项
class AppConfig {
  AppConfig._();

  // ==================== API 配置 ====================

  /// 讯飞 ASR API 地址
  static const String xunfeiAsrBaseUrl =
      'https://api.xfyun.cn/v1/service/v1/iat';

  /// DeepSeek API 地址
  static const String deepseekBaseUrl = 'https://api.deepseek.com/v1';

  /// DeepSeek 默认模型
  static const String defaultModel = 'deepseek-v4-flash';

  /// think 标签
  static const String thinkTag = '<think>';

  /// think 标签结束
  static const String thinkEndTag = '</think>';

  // ==================== 超时配置 ====================

  /// ASR 识别超时时间（毫秒）
  static const int asrTimeout = 30000;

  /// LLM 流式响应超时时间（毫秒）
  static const int llmStreamTimeout = 60000;

  /// LLM 同步响应超时时间（毫秒）
  static const int llmSyncTimeout = 30000;

  /// TTS 合成超时时间（毫秒）
  static const int ttsTimeout = 30000;

  /// 搜索 API 超时时间（毫秒）
  static const int searchTimeout = 10000;

  // ==================== 业务配置 ====================

  /// 最大历史消息数
  static const int maxHistoryLength = 20;

  /// 每页消息数
  static const int maxMessagesPerPage = 50;

  /// 对话摘要最大长度（字）
  static const int maxSummaryLength = 300;

  /// 对话标题最大长度（字）
  static const int maxTitleLength = 20;

  /// 生成标题的温度参数
  static const double titleGenerationTemperature = 0.3;

  /// 摘要生成的温度参数
  static const double summaryGenerationTemperature = 0.3;

  // ==================== 音频配置 ====================

  /// 音频采样率
  static const int audioSampleRate = 16000;

  /// 音频编码格式
  static const String audioFormat = 'wav';

  /// ASR 引擎类型
  static const String asrEngineType = 'sms16k';

  // ==================== 环境配置 ====================

  /// 是否处于调试模式
  static bool get isDebugMode => kDebugMode;

  /// 是否处于发布模式
  static bool get isReleaseMode => kReleaseMode;

  /// 是否处于性能模式
  static bool get isProfileMode => kProfileMode;
}
