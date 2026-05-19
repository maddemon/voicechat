import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';

import '../../data/models/tool_call.dart';
import '../../database/daos/chat_dao.dart';
import '../../database/daos/message_dao.dart';
import '../../domain/models/chat.dart';
import '../../domain/models/message.dart';
import '../../domain/models/project.dart';
import '../../domain/models/settings.dart';
import '../../services/asr_service.dart';
import '../../services/llm_service.dart';
import '../../services/search_service.dart';

class ChatRepository {
  String _apiKey = '';
  LlmService? _llmService;
  final AsrService _asrService;
  final ChatDao _chatDao;
  final MessageDao _messageDao;
  final SearchService _searchService;

  ChatRepository({
    String apiKey = '',
    AsrService? asrService,
    required ChatDao chatDao,
    required MessageDao messageDao,
  })  : _apiKey = apiKey,
        _asrService = asrService ?? AsrService(),
        _chatDao = chatDao,
        _messageDao = messageDao,
        _searchService = SearchService() {
    if (apiKey.isNotEmpty) {
      _llmService = LlmService(apiKey: apiKey);
    }
  }

  void setApiKey(String apiKey) {
    if (_apiKey == apiKey) return;
    _apiKey = apiKey;
    if (_llmService != null && apiKey.isNotEmpty) {
      _llmService!.updateApiKey(apiKey);
    } else if (apiKey.isNotEmpty) {
      _llmService = LlmService(apiKey: apiKey);
    } else {
      _llmService = null;
    }
  }

  void updateSearchConfig({
    required SearchEngine searchEngine,
    required String searchApiKey,
    String searchApiUser = '',
  }) {
    _searchService.updateConfig(
      engine: searchEngine,
      apiKey: searchApiKey,
      apiUser: searchApiUser,
    );
  }

  void updateAsrCredentials({
    required String appId,
    required String apiKey,
    required String apiSecret,
  }) {
    _asrService.updateCredentials(
      appId: appId,
      apiKey: apiKey,
      apiSecret: apiSecret,
    );
  }

  Future<List<Chat>> getRecentChats(int limit) async {
    return _chatDao.getRecent(limit);
  }

  List<Map<String, String>> buildContext({
    required Project project,
    required List<ChatMessage> history,
    required String currentUserMessage,
    String? chatSummary,
    String? projectSummary,
  }) {
    return buildContextMessages(
      systemPrompt: project.systemPrompt,
      history: history,
      currentUserMessage: currentUserMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
      documents: project.documents,
      searchEnabled: _searchService.hasApiKey,
    );
  }

  Stream<String> chatStream({
    required Project project,
    required List<ChatMessage> history,
    required String userMessage,
    String? chatSummary,
    String? projectSummary,
    bool deepThinkingEnabled = false,
    String? defaultModel,
  }) {
    if (_llmService == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }
    final context = buildContext(
      project: project,
      history: history,
      currentUserMessage: userMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
    );
    // 优先使用传入的 defaultModel（来自设置），否则使用 project.model
    final model = defaultModel?.isNotEmpty == true ? defaultModel! : project.model;
    dev.log('[ChatRepository] chatStream using model: $model (defaultModel: $defaultModel, project.model: ${project.model})', name: 'Debug');
    return _llmService!.chatStream(
      messages: context,
      model: model,
      temperature: project.temperature,
      deepThinkingEnabled: deepThinkingEnabled,
    );
  }

  Future<ChatMessage> saveUserMessage({
    required String chatId,
    required String content,
    String? audioPath,
  }) async {
    final message = ChatMessage(
      chatId: chatId,
      role: MessageRole.user,
      content: content,
      audioPath: audioPath,
    );
    return await _messageDao.insert(message);
  }

  Future<ChatMessage> saveAssistantMessage({
    required String chatId,
    required String content,
  }) async {
    final message = ChatMessage(
      chatId: chatId,
      role: MessageRole.assistant,
      content: content,
    );
    return await _messageDao.insert(message);
  }

  Future<List<ChatMessage>> getHistory(String chatId, {int limit = 50}) {
    return _messageDao.getByChatId(chatId, limit: limit);
  }

  Future<Chat> createChat({String? projectId}) {
    return _chatDao.create(projectId: projectId, title: '新对话');
  }

  Future<void> updateChatTitle(String chatId, String title) {
    return _chatDao.updateTitle(chatId, title);
  }

  Future<Chat?> getChat(String chatId) {
    return _chatDao.getById(chatId);
  }

  Future<List<Chat>> getChats(String? projectId) {
    if (projectId != null) {
      return _chatDao.getByProjectId(projectId);
    }
    return _chatDao.getAll();
  }

  Future<void> deleteChat(String chatId) async {
    await _messageDao.deleteByChatId(chatId);
    await _chatDao.delete(chatId);
  }

  Future<String> generateTitle(String firstMessage) async {
    if (_llmService == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }
    final title = await _llmService!.chatSync(
      messages: [
        {
          'role': 'user',
          'content':
              '根据以下用户的第一条消息，为这次对话生成一个简短的标题（不超过20个字），直接返回标题内容，不要任何额外说明。\n\n用户消息：$firstMessage',
        },
      ],
      temperature: 0.3,
    );
    return title.trim();
  }

  Future<String> transcribeAudio(String audioFilePath) async {
    return _asrService.recognize(audioFilePath);
  }

  Future<String> getChatSummary(String chatId) async {
    final chat = await _chatDao.getById(chatId);
    return chat?.summary ?? '';
  }

  Future<void> updateChatSummary(String chatId) async {
    if (_llmService == null) return;
    final messages = await getHistory(chatId);
    if (messages.isEmpty) return;

    final oldSummary = await getChatSummary(chatId);
    final newMessages = messages.map((m) =>
      '${m.role == MessageRole.user ? '用户' : 'AI'}：${m.content}'
    ).join('\n\n');

    final prompt = oldSummary.isNotEmpty
        ? '以下是已有的对话摘要：\n$oldSummary\n\n'
          '以下是新的对话内容：\n$newMessages\n\n'
          '请结合已有摘要和新的内容，生成一份更新的对话摘要（不超过300字），'
          '保留关键信息和结论。'
        : '请总结以下对话的关键内容和结论（不超过300字）：\n\n$newMessages';

    final summary = await _llmService!.chatSync(
      messages: [
        {'role': 'system', 'content': '你是一个对话摘要助手，擅长提炼关键信息。'},
        {'role': 'user', 'content': prompt},
      ],
      temperature: 0.3,
    );
    await _chatDao.updateSummary(chatId, summary.trim());
  }

  Future<String> generateProjectSummary(String projectId) async {
    if (_llmService == null) return '';
    final chats = await _chatDao.getByProjectId(projectId);
    final summaries = chats
        .map((c) => '【${c.title}】${c.summary}')
        .where((s) => s.isNotEmpty)
        .join('\n\n');
    if (summaries.isEmpty) return '';

    final merged = await _llmService!.chatSync(
      messages: [
        {'role': 'system', 'content': '你是一个项目进展摘要助手。'
            '请将以下各个对话的摘要整合为一个连贯的项目进展总结（不超过300字），'
            '按时间顺序梳理关键进展。'},
        {'role': 'user', 'content': summaries},
      ],
      temperature: 0.3,
    );
    return merged.trim();
  }

  // ─── Tool Definitions ────────────────────────────────────────────

  static final List<Map<String, dynamic>> documentTools = [
    {
      'type': 'function',
      'function': {
        'name': 'read_document',
        'description': '阅读参考文档的完整内容。当用户询问文档的细节、或需要查阅某份参考文档的全文才能准确回答时，调用此函数。',
        'parameters': {
          'type': 'object',
          'properties': {
            'filename': {
              'type': 'string',
              'description': '参考文档的文件名，如"人物设定.txt"、"第一章大纲.txt"等',
            },
          },
          'required': ['filename'],
        },
      },
    },
  ];

  static final List<Map<String, dynamic>> webSearchTool = [
    {
      'type': 'function',
      'function': {
        'name': 'web_search',
        'description': '联网搜索互联网。当用户询问实时信息、最新资讯或你不确定的知识时，调用此函数获取最新搜索结果。',
        'parameters': {
          'type': 'object',
          'properties': {
            'query': {
              'type': 'string',
              'description': '搜索关键词，尽量简洁准确',
            },
          },
          'required': ['query'],
        },
      },
    },
  ];

  List<Map<String, dynamic>> _getEnabledTools(Project project) {
    final tools = <Map<String, dynamic>>[];
    if (project.documents.isNotEmpty) {
      tools.addAll(documentTools);
    }
    if (_searchService.hasApiKey) {
      tools.addAll(webSearchTool);
    }
    return tools;
  }

  // ─── Tool-Enabled Streaming ──────────────────────────────────────

  Stream<String> chatStreamWithTools({
    required Project project,
    required List<ChatMessage> history,
    required String userMessage,
    String? chatSummary,
    String? projectSummary,
    bool deepThinkingEnabled = false,
    String? defaultModel,
  }) async* {
    if (_llmService == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }

    // 优先使用传入的 defaultModel（来自设置），否则使用 project.model
    final model = defaultModel?.isNotEmpty == true ? defaultModel! : project.model;

    final context = buildContext(
      project: project,
      history: history,
      currentUserMessage: userMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
    );

    final messages = context
        .map((m) => Map<String, Object?>.from(m))
        .toList();

    final rawResponse = await _llmService!.chatWithTools(
      messages: messages,
      tools: _getEnabledTools(project),
      model: model,
      temperature: project.temperature,
      deepThinkingEnabled: deepThinkingEnabled,
    );

    final toolCalls = _llmService!.parseToolCalls(rawResponse);

    if (toolCalls.isEmpty) {
      final content = rawResponse['choices']?[0]?['message']?['content'] as String? ?? '';
      if (content.isNotEmpty) yield content;
      return;
    }

    messages.add({
      'role': 'assistant',
      'content': null,
      'tool_calls': toolCalls.map((tc) => {
        'id': tc.id,
        'type': 'function',
        'function': {
          'name': tc.name,
          'arguments': jsonEncode(tc.arguments),
        },
      }).toList(),
    });

    for (final tc in toolCalls) {
      final content = await _executeToolCall(project, tc);
      messages.add({
        'role': 'tool',
        'tool_call_id': tc.id,
        'content': content,
      });
    }

    yield* _llmService!.chatStream(
      messages: messages,
      model: model,
      temperature: project.temperature,
      deepThinkingEnabled: deepThinkingEnabled,
    );
  }

  Future<String> _executeToolCall(Project project, ToolCall tc) async {
    if (tc.name == 'read_document') {
      return _readDocumentFile(project, tc.arguments['filename'] as String);
    }
    if (tc.name == 'web_search') {
      final query = tc.arguments['query'] as String? ?? '';
      if (query.isEmpty) return '搜索关键词为空';
      return _searchService.searchAsText(query);
    }
    return '';
  }

  Future<String> _readDocumentFile(Project project, String filename) async {
    final match = project.documents.where(
      (path) => path.endsWith(filename) || path.contains('/$filename'),
    );
    if (match.isEmpty) return '未找到文档: $filename';
    final file = File(match.first);
    if (!await file.exists()) return '文档文件不存在: $filename';
    return await file.readAsString();
  }
}