enum InteractionMode {
  button,
  vad,
  smart,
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

  AppSettings({
    this.deepseekApiKey = '',
    this.model = 'deepseek-chat',
    this.ttsEnabled = true,
    this.ttsSpeed = 0.5,
    this.maxHistoryLength = 20,
    this.interactionMode = InteractionMode.button,
    this.xunfeiAppId = '',
    this.xunfeiApiKey = '',
    this.xunfeiApiSecret = '',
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
    };
  }

  factory AppSettings.fromMap(Map<String, String> map) {
    return AppSettings(
      deepseekApiKey: map['deepseekApiKey'] ?? '',
      model: map['model'] ?? 'deepseek-chat',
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
    );
  }
}