import 'dart:developer' as dev;

import 'package:get_it/get_it.dart';
import 'package:openai_dart/openai_dart.dart' as oai;
import 'package:voicechat_app/config/app_config.dart';
import 'package:voicechat_app/config/model_registry.dart';

import '../../../database/daos/chat_dao.dart';
import '../../../domain/models/message.dart';
import '../../../domain/models/project.dart';
import '../../../domain/models/question_option.dart';
import '../../../domain/models/settings.dart';
import '../../../services/document_service.dart';
import '../../../services/llm_client.dart';
import '../../../services/memory_service.dart';
import '../../../services/search_service.dart';
import '../../../services/tool_definitions.dart';
import '../../../services/tool_executor.dart';
import '../../../utils/context_budget.dart';

sealed class ChatStreamEvent {}

class ChatTextEvent extends ChatStreamEvent {
  final String token;
  final bool isReasoning;
  ChatTextEvent(this.token, {this.isReasoning = false});
}

class ChatToolCallsStartedEvent extends ChatStreamEvent {
  final List<CompletedToolCall> toolCalls;
  ChatToolCallsStartedEvent(this.toolCalls);
}

class ChatToolCallCompletedEvent extends ChatStreamEvent {
  final String toolCallId;
  final String summary;
  final String? detail;
  final DocumentChange? documentChange;
  final List<QuestionOption>? options;
  ChatToolCallCompletedEvent(
    this.toolCallId,
    this.summary, {
    this.detail,
    this.documentChange,
    this.options,
  });
}

class ChatStreamMixin {
  LlmClient? _llmClient;
  final SearchService _searchService;
  final ToolExecutor _toolExecutor;

  ChatStreamMixin({
    LlmClient? llmClient,
    required SearchService searchService,
    required ToolExecutor toolExecutor,
  })  : _llmClient = llmClient,
        _searchService = searchService,
        _toolExecutor = toolExecutor;

  void setLlmClient(LlmClient? client) {
    _llmClient = client;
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

  Future<List<oai.ChatMessage>> buildContext({
    required Project project,
    required List<ChatMessage> history,
    required String currentUserMessage,
    String? chatSummary,
    String? projectSummary,
    String? focusDocument,
    String? documentIndex,
    String? memoryContext,
    String? otherChatSummaries,
  }) async {
    List<String> docDisplayNames = [];
    if (project.documents.isNotEmpty) {
      try {
        final documentService = GetIt.instance<DocumentService>();
        final metas = await documentService.listDocumentMetas(project.id);
        docDisplayNames = metas.map((m) => m.displayName ?? m.id).toList();
      } catch (_) {
        docDisplayNames = project.documents;
      }
    }
    return buildApiContextMessages(
      systemPrompt: project.systemPrompt,
      history: history,
      currentUserMessage: currentUserMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
      documents: docDisplayNames,
      searchEnabled: _searchService.hasApiKey,
      focusDocument: focusDocument,
      documentIndex: documentIndex,
      memoryContext: memoryContext,
      otherChatSummaries: otherChatSummaries,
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
  }) async* {
    if (_llmClient == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }
    final context = await buildContext(
      project: project,
      history: history,
      currentUserMessage: userMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
    );
    final model =
        defaultModel?.isNotEmpty == true ? defaultModel! : project.model;
    dev.log(
      '[ChatStreamMixin] chatStream using model: $model',
      name: 'Debug',
    );

    await for (final event in _llmClient!.chatStream(
      messages: context,
      model: model,
      temperature: project.temperature,
      deepThinkingEnabled: deepThinkingEnabled,
    )) {
      if (event is TextTokenEvent) {
        if (event.isReasoning) {
          yield '${AppConfig.thinkTag}${event.token}${AppConfig.thinkEndTag}';
        } else {
          yield event.token;
        }
      }
    }
  }

  Stream<ChatStreamEvent> chatStreamWithTools({
    required Project project,
    required List<ChatMessage> history,
    required String userMessage,
    String? chatSummary,
    String? projectSummary,
    bool deepThinkingEnabled = false,
    String? defaultModel,
    String? focusDocument,
    bool contextInjectionEnabled = true,
    String? currentChatId,
  }) async* {
    if (_llmClient == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }

    final model =
        defaultModel?.isNotEmpty == true ? defaultModel! : project.model;

    String? documentIndex;
    String? memoryContext;
    String? otherChatSummaries;

    if (contextInjectionEnabled) {
      try {
        documentIndex = await GetIt.instance<DocumentService>()
            .buildDocumentIndex(project.id);
      } catch (_) {}

      try {
        final memoryService = GetIt.instance<MemoryService>();
        final projectMemories =
            await memoryService.search(project.id, userMessage);
        final globalMemories = await memoryService.searchGlobal(userMessage);
        final allContents = <String>[];
        for (final m in globalMemories) {
          allContents.add(m.content);
        }
        for (final m in projectMemories) {
          allContents.add(m.content);
        }
        if (allContents.isNotEmpty) {
          memoryContext = allContents.toSet().toList().join('\n');
        }
      } catch (_) {}

      try {
        final summaries =
            await GetIt.instance<ChatDao>().getSummariesByProject(project.id);
        if (summaries.isNotEmpty) {
          final filtered = currentChatId != null ? summaries : summaries;
          otherChatSummaries =
              filtered.map((s) => '${s.title}: ${s.summary}').join('\n');
        }
      } catch (_) {}

      if (documentIndex != null ||
          memoryContext != null ||
          otherChatSummaries != null) {
        final budget = ContextBudget(
          modelInfo: ModelRegistry.get(model),
        );
        final result = budget.allocate(
          documentIndex: documentIndex ?? '',
          memoryContext: memoryContext ?? '',
          otherChatSummaries: otherChatSummaries ?? '',
          historyTokens: history.length * 50,
        );
        documentIndex = result.documentIndex;
        memoryContext = result.memoryContext;
        otherChatSummaries = result.otherChatSummaries;
      }
    }

    var currentMessages = await buildContext(
      project: project,
      history: history,
      currentUserMessage: userMessage,
      chatSummary: chatSummary,
      projectSummary: projectSummary,
      focusDocument: focusDocument,
      documentIndex: documentIndex,
      memoryContext: memoryContext,
      otherChatSummaries: otherChatSummaries,
    );

    final searchEnabled = _searchService.hasApiKey;
    final enabledTools = ToolDefinitions.getEnabledTools(
      project,
      searchEnabled: searchEnabled,
    );
    dev.log(
      '[ChatStreamMixin] chatStreamWithTools: searchEnabled=$searchEnabled, '
      'tools=${enabledTools.length}, engine=${_searchService.engineName}',
      name: 'Debug',
    );

    const maxRounds = 5;

    for (var round = 0; round < maxRounds; round++) {
      var completedToolCalls = <CompletedToolCall>[];
      String? roundReasoning;
      String? roundText;
      var hasToolCalls = false;

      await for (final event in _llmClient!.chatStream(
        messages: currentMessages,
        model: model,
        tools: enabledTools,
        temperature: project.temperature,
        deepThinkingEnabled: deepThinkingEnabled,
      )) {
        switch (event) {
          case TextTokenEvent(:final token, :final isReasoning):
            yield ChatTextEvent(token, isReasoning: isReasoning);
          case ToolCallsEvent(
              :final toolCalls,
              :final reasoningContent,
              :final textContent
            ):
            completedToolCalls = toolCalls;
            roundReasoning = reasoningContent;
            roundText = textContent;
            hasToolCalls = true;
        }
      }

      if (!hasToolCalls) break;

      yield ChatToolCallsStartedEvent(completedToolCalls);

      final results = await _toolExecutor.execute(project, completedToolCalls);
      for (final r in results) {
        yield ChatToolCallCompletedEvent(
          r.toolCallId,
          r.toSummary(Duration.zero),
          detail: r.result,
          documentChange: r.documentChange,
          options: r.options,
        );
      }

      currentMessages.add(oai.AssistantMessage(
        content: roundText,
        reasoningContent: roundReasoning,
        toolCalls: completedToolCalls
            .map((tc) => oai.ToolCall.functionCall(
                  id: tc.id,
                  call: oai.FunctionCall(
                    name: tc.name,
                    arguments: tc.arguments,
                  ),
                ))
            .toList(),
      ));
      for (final r in results) {
        currentMessages.add(oai.ChatMessage.tool(
          toolCallId: r.toolCallId,
          content: r.result,
        ));
      }
    }
  }
}
