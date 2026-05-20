import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';

import '../../../data/models/tool_call.dart';
import '../../../domain/models/chat.dart';
import '../../../domain/models/message.dart';
import '../../../domain/models/project.dart';
import '../../../domain/models/settings.dart';
import '../../../services/llm_service.dart';
import '../../../services/search_service.dart';

/// ChatRepository 的流式对话和 Tool 调用模块
class ChatStreamMixin {
  String _apiKey = '';
  LlmService? _llmService;
  final SearchService _searchService;

  ChatStreamMixin({
    String apiKey = '',
    required SearchService searchService,
  })  : _apiKey = apiKey,
        _searchService = searchService {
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
    required SearchEngine engine,
    required String apiKey,
    String apiUser = '',
  }) {
    _searchService.updateConfig(
      engine: engine,
      apiKey: apiKey,
      apiUser: apiUser,
    );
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
    final model =
        defaultModel?.isNotEmpty == true ? defaultModel! : project.model;
    dev.log(
        '[ChatRepository] chatStream using model: $model (defaultModel: $defaultModel, project.model: ${project.model})',
        name: 'Debug');
    return _llmService!.chatStream(
      messages: context,
      model: model,
      temperature: project.temperature,
      deepThinkingEnabled: deepThinkingEnabled,
    );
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
    final model =
        defaultModel?.isNotEmpty == true ? defaultModel! : project.model;

    final context = buildContext(
      project: project,
      history: history,
      currentUserMessage: userMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
    );

    final messages = context.map((m) => Map<String, Object?>.from(m)).toList();

    final rawResponse = await _llmService!.chatWithTools(
      messages: messages,
      tools: _getEnabledTools(project),
      model: model,
      temperature: project.temperature,
      deepThinkingEnabled: deepThinkingEnabled,
    );

    final toolCalls = _llmService!.parseToolCalls(rawResponse);

    if (toolCalls.isEmpty) {
      final content =
          rawResponse['choices']?[0]?['message']?['content'] as String? ?? '';
      if (content.isNotEmpty) yield content;
      return;
    }

    messages.add({
      'role': 'assistant',
      'content': null,
      'tool_calls': toolCalls
          .map((tc) => {
                'id': tc.id,
                'type': 'function',
                'function': {
                  'name': tc.name,
                  'arguments': jsonEncode(tc.arguments),
                },
              })
          .toList(),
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
