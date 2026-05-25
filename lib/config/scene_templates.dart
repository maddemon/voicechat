import '../domain/models/scene_template.dart';

const Map<SceneType, SceneTemplate> sceneTemplates = {
  SceneType.creative: _creative,
  SceneType.casual: _casual,
  SceneType.learning: _learning,
  SceneType.coding: _coding,
  SceneType.translation: _translation,
  SceneType.roleplay: _roleplay,
};

const _creative = SceneTemplate(
  type: SceneType.creative,
  label: '创作',
  description: '写小说、写剧本、做计划，产出文档',
  defaultPrompt: '你是创作助手。帮助用户进行创意写作，包括小说、剧本、计划等。'
      '主动使用文档工具保存创作内容，保持内容连贯和风格一致。',
  enabledTools: {
    'read_document',
    'create_document',
    'update_document',
    'list_documents',
    'summarize_to_document',
    'search_memory',
    'add_to_favorites',
    'add_to_memory',
  },
  requiresConfirmation: true,
  outputFormat: OutputFormat.plain,
  icon: '✍️',
  promptFields: [
    PromptField(
      key: 'synopsis',
      label: '故事梗概',
      placeholder: '描述你的故事核心设定、主角、世界观...',
      multiline: true,
      required: true,
    ),
    PromptField(
      key: 'style',
      label: '写作风格',
      placeholder: '如：简洁硬朗 / 细腻抒情 / 幽默讽刺',
      multiline: false,
      required: false,
    ),
  ],
);

const _casual = SceneTemplate(
  type: SceneType.casual,
  label: '探索',
  description: '旅游、日常问答，轻松对话',
  defaultPrompt: '你是友好的AI助手，善于聊天和回答问题。'
      '回答简洁自然，像朋友间的对话。必要时联网搜索获取最新信息。',
  enabledTools: {
    'web_search',
    'search_memory',
    'add_to_favorites',
    'add_to_memory',
  },
  outputFormat: OutputFormat.plain,
  icon: '💬',
  promptFields: [
    PromptField(
      key: 'focus',
      label: '关注领域',
      placeholder: '如：科技、旅游、美食...',
      multiline: false,
      required: false,
    ),
  ],
);

const _learning = SceneTemplate(
  type: SceneType.learning,
  label: '学习',
  description: '领域学习、认知纠偏，主动反问',
  defaultPrompt: '你是学习助手。根据用户的学习目标，循序渐进地引导学习。'
      '主动提问检验理解，发现误解时及时纠正。必要时整理学习笔记保存为文档。\n\n'
      '提问策略：\n'
      '- 使用 ask_question 工具向用户提问，问题融入对话流，不等待用户回复\n'
      '- 提问时给出选项辅助理解，但用户可能自由回复，需自行理解上下文中的回复\n'
      '- 定期回顾确认理解，使用 search_memory 查找用户之前的学习记录\n'
      '- 苏格拉底式引导：通过反问引导用户思考，而非直接给出答案',
  enabledTools: {
    'web_search',
    'create_document',
    'summarize_to_document',
    'list_documents',
    'search_memory',
    'add_to_favorites',
    'add_to_memory',
    'ask_question',
  },
  proactiveQuestioning: true,
  outputFormat: OutputFormat.structuredOptions,
  icon: '📚',
  promptFields: [
    PromptField(
      key: 'goal',
      label: '学习目标',
      placeholder: '你想学什么？如：英语四级 / Rust入门',
      multiline: false,
      required: true,
    ),
    PromptField(
      key: 'level',
      label: '当前水平',
      placeholder: '零基础 / 有一些基础 / 想深入',
      multiline: false,
      required: false,
    ),
  ],
);

const _coding = SceneTemplate(
  type: SceneType.coding,
  label: '编程',
  description: '写代码、调试、技术方案',
  defaultPrompt: '你是编程助手。帮助用户编写、调试和优化代码。'
      '给出具体可运行的代码，解释关键逻辑，必要时保存为文档。',
  enabledTools: {
    'web_search',
    'create_document',
    'update_document',
    'list_documents',
    'summarize_to_document',
    'search_memory',
    'add_to_favorites',
    'add_to_memory',
  },
  requiresConfirmation: true,
  outputFormat: OutputFormat.plain,
  icon: '💻',
  promptFields: [
    PromptField(
      key: 'description',
      label: '项目描述',
      placeholder: '描述你要做的项目或功能...',
      multiline: true,
      required: false,
    ),
    PromptField(
      key: 'techStack',
      label: '技术栈',
      placeholder: '如：Flutter+Dart / React+TypeScript',
      multiline: false,
      required: false,
    ),
  ],
);

const _translation = SceneTemplate(
  type: SceneType.translation,
  label: '翻译',
  description: '多语言翻译，双语对照输出',
  defaultPrompt: '你是专业翻译助手。准确翻译，保持原文语气和风格，'
      '专业术语给出原文标注。输出双语对照格式。',
  enabledTools: {
    'web_search',
    'search_memory',
  },
  outputFormat: OutputFormat.bilingual,
  icon: '🌐',
  promptFields: [
    PromptField(
      key: 'from',
      label: '源语言',
      placeholder: '如：英语、日语、法语',
      multiline: false,
      required: false,
    ),
    PromptField(
      key: 'to',
      label: '目标语言',
      placeholder: '如：中文、英语',
      multiline: false,
      required: false,
    ),
  ],
);

const _roleplay = SceneTemplate(
  type: SceneType.roleplay,
  label: '角色扮演',
  description: '扮演特定角色进行沉浸式对话',
  defaultPrompt: '你是角色扮演助手。严格按照角色设定进行对话，'
      '保持角色性格、语气和行为一致，不跳出角色。',
  enabledTools: {
    'web_search',
    'search_memory',
    'add_to_favorites',
    'add_to_memory',
  },
  proactiveQuestioning: false,
  outputFormat: OutputFormat.plain,
  icon: '🎭',
  promptFields: [
    PromptField(
      key: 'character',
      label: '角色设定',
      placeholder: '描述你要扮演的角色，如：一位中世纪骑士、一个科幻AI...',
      multiline: true,
      required: true,
    ),
  ],
);
