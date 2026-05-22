enum InteractionMode {
  button,
  vad,
  smart,
}

enum SearchEngine {
  duckduckgo,
  bing,
  yandex,
}

enum AsrEngine {
  xunfei,
  sherpaOnnx,
}

enum EmbeddingProvider {
  openai,
  deepseek,
  siliconflow,
  zhipu,
  tongyi;

  String get defaultBaseUrl => switch (this) {
        EmbeddingProvider.openai => 'https://api.openai.com',
        EmbeddingProvider.deepseek => 'https://api.deepseek.com',
        EmbeddingProvider.siliconflow => 'https://api.siliconflow.cn',
        EmbeddingProvider.zhipu => 'https://open.bigmodel.cn',
        EmbeddingProvider.tongyi => 'https://dashscope.aliyuncs.com',
      };

  String get defaultEndpoint => switch (this) {
        EmbeddingProvider.openai => '/v1/embeddings',
        EmbeddingProvider.deepseek => '/v1/embeddings',
        EmbeddingProvider.siliconflow => '/v1/embeddings',
        EmbeddingProvider.zhipu => '/api/paas/v4/embeddings',
        EmbeddingProvider.tongyi => '/v1/embeddings',
      };

  String get defaultModel => switch (this) {
        EmbeddingProvider.openai => 'text-embedding-3-small',
        EmbeddingProvider.deepseek => 'deepseek-embedding',
        EmbeddingProvider.siliconflow => 'BAAI/bge-large-zh-v1.5',
        EmbeddingProvider.zhipu => 'embedding-3',
        EmbeddingProvider.tongyi => 'text-embedding-v3',
      };
}

class AppSettings {
  final String deepseekApiKey;
  final String model;
  final bool ttsEnabled;
  final double ttsSpeed;
  final int maxHistoryLength;
  final InteractionMode interactionMode;
  final String xunfeiAppId;
  final String xunfeiApiKey;
  final String xunfeiApiSecret;
  final SearchEngine searchEngine;
  final String searchApiKey;
  final bool deepThinkingEnabled;
  final AsrEngine asrEngine;
  final double vadMinSilenceDuration;
  final String asrLanguageCode;
  final bool asrMultiLangEnabled;
  final int interruptDelayMs;
  final double audioDetectionThreshold;
  final int maxRecordingDurationMs;
  final bool soundAlertEnabled;
  final bool contextInjectionEnabled;
  final String embeddingBaseUrl;
  final String embeddingApiKey;
  final String embeddingModel;
  final String embeddingEndpoint;

  AppSettings({
    this.deepseekApiKey = '',
    this.model = 'deepseek-v4-flash',
    this.ttsEnabled = true,
    this.ttsSpeed = 0.5,
    this.maxHistoryLength = 20,
    this.interactionMode = InteractionMode.button,
    this.xunfeiAppId = '',
    this.xunfeiApiKey = '',
    this.xunfeiApiSecret = '',
    this.searchEngine = SearchEngine.duckduckgo,
    this.searchApiKey = '',
    this.deepThinkingEnabled = false,
    this.asrEngine = AsrEngine.sherpaOnnx,
    this.vadMinSilenceDuration = 3.0,
    this.asrLanguageCode = 'zh',
    this.asrMultiLangEnabled = false,
    this.interruptDelayMs = 1000,
    this.audioDetectionThreshold = 0.5,
    this.maxRecordingDurationMs = 60000,
    this.soundAlertEnabled = true,
    this.contextInjectionEnabled = true,
    this.embeddingBaseUrl = '',
    this.embeddingApiKey = '',
    this.embeddingModel = '',
    this.embeddingEndpoint = '/v1/embeddings',
  });

  AppSettings copyWith({
    String? deepseekApiKey,
    String? model,
    bool? ttsEnabled,
    double? ttsSpeed,
    int? maxHistoryLength,
    InteractionMode? interactionMode,
    String? xunfeiAppId,
    String? xunfeiApiKey,
    String? xunfeiApiSecret,
    SearchEngine? searchEngine,
    String? searchApiKey,
    bool? deepThinkingEnabled,
    AsrEngine? asrEngine,
    double? vadMinSilenceDuration,
    String? asrLanguageCode,
    bool? asrMultiLangEnabled,
    int? interruptDelayMs,
    double? audioDetectionThreshold,
    int? maxRecordingDurationMs,
    bool? soundAlertEnabled,
    bool? contextInjectionEnabled,
    String? embeddingBaseUrl,
    String? embeddingApiKey,
    String? embeddingModel,
    String? embeddingEndpoint,
  }) {
    return AppSettings(
      deepseekApiKey: deepseekApiKey ?? this.deepseekApiKey,
      model: model ?? this.model,
      ttsEnabled: ttsEnabled ?? this.ttsEnabled,
      ttsSpeed: ttsSpeed ?? this.ttsSpeed,
      maxHistoryLength: maxHistoryLength ?? this.maxHistoryLength,
      interactionMode: interactionMode ?? this.interactionMode,
      xunfeiAppId: xunfeiAppId ?? this.xunfeiAppId,
      xunfeiApiKey: xunfeiApiKey ?? this.xunfeiApiKey,
      xunfeiApiSecret: xunfeiApiSecret ?? this.xunfeiApiSecret,
      searchEngine: searchEngine ?? this.searchEngine,
      searchApiKey: searchApiKey ?? this.searchApiKey,
      deepThinkingEnabled: deepThinkingEnabled ?? this.deepThinkingEnabled,
      asrEngine: asrEngine ?? this.asrEngine,
      vadMinSilenceDuration:
          vadMinSilenceDuration ?? this.vadMinSilenceDuration,
      asrLanguageCode: asrLanguageCode ?? this.asrLanguageCode,
      asrMultiLangEnabled: asrMultiLangEnabled ?? this.asrMultiLangEnabled,
      interruptDelayMs: interruptDelayMs ?? this.interruptDelayMs,
      audioDetectionThreshold:
          audioDetectionThreshold ?? this.audioDetectionThreshold,
      maxRecordingDurationMs:
          maxRecordingDurationMs ?? this.maxRecordingDurationMs,
      soundAlertEnabled: soundAlertEnabled ?? this.soundAlertEnabled,
      contextInjectionEnabled:
          contextInjectionEnabled ?? this.contextInjectionEnabled,
      embeddingBaseUrl: embeddingBaseUrl ?? this.embeddingBaseUrl,
      embeddingApiKey: embeddingApiKey ?? this.embeddingApiKey,
      embeddingModel: embeddingModel ?? this.embeddingModel,
      embeddingEndpoint: embeddingEndpoint ?? this.embeddingEndpoint,
    );
  }

  Map<String, String> toMap() {
    return {
      'deepseekApiKey': deepseekApiKey,
      'model': model,
      'ttsEnabled': ttsEnabled.toString(),
      'ttsSpeed': ttsSpeed.toString(),
      'maxHistoryLength': maxHistoryLength.toString(),
      'interactionMode': interactionMode.name,
      'xunfeiAppId': xunfeiAppId,
      'xunfeiApiKey': xunfeiApiKey,
      'xunfeiApiSecret': xunfeiApiSecret,
      'searchEngine': searchEngine.name,
      'searchApiKey': searchApiKey,
      'deepThinkingEnabled': deepThinkingEnabled.toString(),
      'asrEngine': asrEngine.name,
      'vadMinSilenceDuration': vadMinSilenceDuration.toString(),
      'asrLanguageCode': asrLanguageCode,
      'asrMultiLangEnabled': asrMultiLangEnabled.toString(),
      'interruptDelayMs': interruptDelayMs.toString(),
      'audioDetectionThreshold': audioDetectionThreshold.toString(),
      'maxRecordingDurationMs': maxRecordingDurationMs.toString(),
      'soundAlertEnabled': soundAlertEnabled.toString(),
      'contextInjectionEnabled': contextInjectionEnabled.toString(),
      'embeddingBaseUrl': embeddingBaseUrl,
      'embeddingApiKey': embeddingApiKey,
      'embeddingModel': embeddingModel,
      'embeddingEndpoint': embeddingEndpoint,
    };
  }

  factory AppSettings.fromMap(Map<String, String> map) {
    return AppSettings(
      deepseekApiKey: map['deepseekApiKey'] ?? '',
      model: map['model'] ?? 'deepseek-v4-flash',
      ttsEnabled: map['ttsEnabled'] == 'true',
      ttsSpeed: double.tryParse(map['ttsSpeed'] ?? '') ?? 0.5,
      maxHistoryLength: int.tryParse(map['maxHistoryLength'] ?? '') ?? 20,
      interactionMode: InteractionMode.values.firstWhere(
        (e) => e.name == map['interactionMode'],
        orElse: () => InteractionMode.button,
      ),
      xunfeiAppId: map['xunfeiAppId'] ?? '',
      xunfeiApiKey: map['xunfeiApiKey'] ?? '',
      xunfeiApiSecret: map['xunfeiApiSecret'] ?? '',
      searchEngine: SearchEngine.values.firstWhere(
        (e) => e.name == map['searchEngine'],
        orElse: () => SearchEngine.duckduckgo,
      ),
      searchApiKey: map['searchApiKey'] ?? '',
      deepThinkingEnabled: map['deepThinkingEnabled'] == 'true',
      asrEngine: AsrEngine.values.firstWhere(
        (e) => e.name == map['asrEngine'],
        orElse: () => AsrEngine.sherpaOnnx,
      ),
      vadMinSilenceDuration:
          double.tryParse(map['vadMinSilenceDuration'] ?? '') ?? 3.0,
      asrLanguageCode: map['asrLanguageCode'] ?? 'zh',
      asrMultiLangEnabled: map['asrMultiLangEnabled'] == 'true',
      interruptDelayMs: int.tryParse(map['interruptDelayMs'] ?? '') ?? 1000,
      audioDetectionThreshold:
          double.tryParse(map['audioDetectionThreshold'] ?? '') ?? 0.5,
      maxRecordingDurationMs:
          int.tryParse(map['maxRecordingDurationMs'] ?? '') ?? 60000,
      soundAlertEnabled: map['soundAlertEnabled'] != 'false',
      contextInjectionEnabled: map['contextInjectionEnabled'] != 'false',
      embeddingBaseUrl: map['embeddingBaseUrl'] ?? '',
      embeddingApiKey: map['embeddingApiKey'] ?? '',
      embeddingModel: map['embeddingModel'] ?? '',
      embeddingEndpoint: map['embeddingEndpoint'] ?? '/v1/embeddings',
    );
  }
}
