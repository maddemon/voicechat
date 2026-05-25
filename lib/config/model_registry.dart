class ModelInfo {
  final String id;
  final String displayName;
  final String providerId;
  final String baseUrl;
  final int maxContextTokens;
  final int maxOutputTokens;
  final bool supportsCache;
  final bool supportsMultimodal;

  const ModelInfo({
    required this.id,
    required this.displayName,
    required this.providerId,
    required this.baseUrl,
    required this.maxContextTokens,
    required this.maxOutputTokens,
    required this.supportsCache,
    this.supportsMultimodal = false,
  });
}

class ModelRegistry {
  ModelRegistry._();

  static const Map<String, ModelInfo> models = {
    // ── DeepSeek ──
    'deepseek-v4-flash': ModelInfo(
      id: 'deepseek-v4-flash',
      displayName: 'DeepSeek V4 Flash',
      providerId: 'deepseek',
      baseUrl: 'https://api.deepseek.com/v1',
      maxContextTokens: 1000000,
      maxOutputTokens: 384000,
      supportsCache: true,
      supportsMultimodal: false,
    ),
    'deepseek-v4-pro': ModelInfo(
      id: 'deepseek-v4-pro',
      displayName: 'DeepSeek V4 Pro',
      providerId: 'deepseek',
      baseUrl: 'https://api.deepseek.com/v1',
      maxContextTokens: 1000000,
      maxOutputTokens: 384000,
      supportsCache: true,
      supportsMultimodal: false,
    ),

    // ── Kimi ──
    'kimi-k2.6': ModelInfo(
      id: 'kimi-k2.6',
      displayName: 'Kimi K2.6',
      providerId: 'kimi',
      baseUrl: 'https://api.moonshot.cn/v1',
      maxContextTokens: 128000,
      maxOutputTokens: 16384,
      supportsCache: false,
      supportsMultimodal: true,
    ),

    // ─ GLM (智谱) ──
    'glm-5': ModelInfo(
      id: 'glm-5',
      displayName: 'GLM-5',
      providerId: 'glm',
      baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
      maxContextTokens: 128000,
      maxOutputTokens: 16384,
      supportsCache: false,
      supportsMultimodal: true,
    ),
    'glm-5.1': ModelInfo(
      id: 'glm-5.1',
      displayName: 'GLM-5.1',
      providerId: 'glm',
      baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
      maxContextTokens: 128000,
      maxOutputTokens: 16384,
      supportsCache: false,
      supportsMultimodal: true,
    ),

    // ── MiniMax ─
    'minimax-m2.7': ModelInfo(
      id: 'minimax-m2.7',
      displayName: 'MiniMax-M2.7',
      providerId: 'minimax',
      baseUrl: 'https://api.minimaxi.com/v1',
      maxContextTokens: 128000,
      maxOutputTokens: 16384,
      supportsCache: false,
      supportsMultimodal: true,
    ),

    // ── 豆包 (ByteDance) ──
    'doubao-seed-2-0-pro-260215': ModelInfo(
      id: 'doubao-seed-2-0-pro-260215',
      displayName: 'Doubao Seed 2.0 Pro',
      providerId: 'doubao',
      baseUrl: 'https://ark.cn-beijing.volces.com/api/v3',
      maxContextTokens: 128000,
      maxOutputTokens: 16384,
      supportsCache: false,
      supportsMultimodal: true,
    ),

    // ── 通义千问 (阿里) ──
    'qwen3.6-plus': ModelInfo(
      id: 'qwen3.6-plus',
      displayName: 'Qwen Max 2026',
      providerId: 'qwen',
      baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
      maxContextTokens: 128000,
      maxOutputTokens: 16384,
      supportsCache: false,
      supportsMultimodal: false,
    ),
    // ── OpenAI ─
    'gpt-5.5': ModelInfo(
      id: 'gpt-5.5',
      displayName: 'GPT-5.5',
      providerId: 'openai',
      baseUrl: 'https://api.openai.com/v1',
      maxContextTokens: 128000,
      maxOutputTokens: 16384,
      supportsCache: false,
      supportsMultimodal: true,
    ),

    // ── Google Gemini ──
    'gemini-3.5-flash': ModelInfo(
      id: 'gemini-3.5-flash',
      displayName: 'Gemini 3.5 Flash',
      providerId: 'gemini',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
      maxContextTokens: 1000000,
      maxOutputTokens: 65536,
      supportsCache: false,
      supportsMultimodal: true,
    ),
  };

  static const Map<String, String> providerDisplayNames = {
    'deepseek': 'DeepSeek',
    'kimi': 'Kimi',
    'glm': 'GLM (智谱)',
    'minimax': 'MiniMax',
    'doubao': '豆包',
    'qwen': '通义千问',
    'hunyuan': '混元',
    'openai': 'OpenAI',
    'gemini': 'Google Gemini',
  };

  static const ModelInfo _unknown = ModelInfo(
    id: 'unknown',
    displayName: 'Unknown',
    providerId: 'unknown',
    baseUrl: '',
    maxContextTokens: 32000,
    maxOutputTokens: 4096,
    supportsCache: false,
  );

  static ModelInfo get(String modelId) {
    return models[modelId] ?? _unknown;
  }

  static List<ModelInfo> get all => models.values.toList();

  static bool supportsMultimodal(String modelId) {
    return models[modelId]?.supportsMultimodal ?? false;
  }

  static List<ModelInfo> getAvailableModels(
      List<String> configuredProviderIds) {
    return models.values
        .where((m) => configuredProviderIds.contains(m.providerId))
        .toList();
  }

  static String? getDefaultBaseUrl(String providerId) {
    return models.values
        .where((m) => m.providerId == providerId)
        .map((m) => m.baseUrl)
        .firstOrNull;
  }
}
