import 'dart:developer' as dev;

import '../../../data/models/tool_call.dart';
import '../../../domain/models/message.dart';
import '../../../domain/models/project.dart';
import '../../../domain/models/settings.dart';
import '../../../services/llm_service.dart';
import '../../../services/search_service.dart';
import '../../../services/tool_agent.dart';

class ChatStreamMixin {
  String _apiKey = '';
  LlmService? _llmService;
  final SearchService _searchService;
  final ToolAgent _toolAgent;

  ChatStreamMixin({
    String apiKey = '',
    required SearchService searchService,
    required ToolAgent toolAgent,
  })  : _apiKey = apiKey,
        _searchService = searchService,
        _toolAgent = toolAgent {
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
    String? focusDocument,
  }) {
    return buildContextMessages(
      systemPrompt: project.systemPrompt,
      history: history,
      currentUserMessage: currentUserMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
      documents: project.documents,
      searchEnabled: _searchService.hasApiKey,
      focusDocument: focusDocument,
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

  Stream<String> chatStreamWithTools({
    required Project project,
    required List<ChatMessage> history,
    required String userMessage,
    String? chatSummary,
    String? projectSummary,
    bool deepThinkingEnabled = false,
    String? defaultModel,
    String? focusDocument,
  }) async* {
    if (_llmService == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }

    final model =
        defaultModel?.isNotEmpty == true ? defaultModel! : project.model;

    final context = buildContext(
      project: project,
      history: history,
      currentUserMessage: userMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
      focusDocument: focusDocument,
    );

    final messagesForProbe =
        context.map((m) => Map<String, Object?>.from(m)).toList();

    final enabledTools = ToolAgent.getEnabledTools(
      project,
      searchEnabled: _searchService.hasApiKey,
    );

    final probeResponse = await _llmService!.chatWithTools(
      messages: messagesForProbe,
      tools: enabledTools,
      model: model,
      temperature: project.temperature,
      deepThinkingEnabled: false,
    );

    final toolCalls = _llmService!.parseToolCalls(probeResponse);

    if (toolCalls.isEmpty) {
      final content =
          probeResponse['choices']?[0]?['message']?['content'] as String? ?? '';
      if (content.isNotEmpty) yield content;
      return;
    }

    final toolResults = await _toolAgent.executeToolCalls(project, toolCalls);
    final toolReport = _toolAgent.buildToolReport(toolResults);

    final messagesWithReport =
        context.map((m) => Map<String, Object?>.from(m)).toList();
    messagesWithReport.add({
      'role': 'system',
      'content': '你刚才调用了以下工具，结果如下：\n$toolReport\n请根据这些结果，用自然语言回复用户。',
    });

    yield* _llmService!.chatStream(
      messages: messagesWithReport,
      model: model,
      temperature: project.temperature,
      deepThinkingEnabled: deepThinkingEnabled,
    );
  }
}
