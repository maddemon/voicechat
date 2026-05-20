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
    );
  }
}