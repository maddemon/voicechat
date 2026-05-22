class ModelInfo {
  final String id;
  final String displayName;
  final int maxContextTokens;
  final int maxOutputTokens;
  final bool supportsCache;

  const ModelInfo({
    required this.id,
    required this.displayName,
    required this.maxContextTokens,
    required this.maxOutputTokens,
    required this.supportsCache,
  });
}

class ModelRegistry {
  ModelRegistry._();

  static const Map<String, ModelInfo> models = {
    'deepseek-v4-flash': ModelInfo(
      id: 'deepseek-v4-flash',
      displayName: 'DeepSeek V4 Flash',
      maxContextTokens: 1000000,
      maxOutputTokens: 384000,
      supportsCache: true,
    ),
    'deepseek-v4-pro': ModelInfo(
      id: 'deepseek-v4-pro',
      displayName: 'DeepSeek V4 Pro',
      maxContextTokens: 1000000,
      maxOutputTokens: 384000,
      supportsCache: true,
    ),
  };

  static const ModelInfo _unknown = ModelInfo(
    id: 'unknown',
    displayName: 'Unknown',
    maxContextTokens: 32000,
    maxOutputTokens: 4096,
    supportsCache: false,
  );

  static ModelInfo get(String modelId) {
    return models[modelId] ?? _unknown;
  }

  static List<ModelInfo> get all => models.values.toList();
}
