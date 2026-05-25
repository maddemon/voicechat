import 'dart:developer' as dev;

import 'package:openai_dart/openai_dart.dart' as oai;
import 'package:voicechat_app/config/app_config.dart';

import '../../../domain/models/media_attachment.dart';
import '../../../domain/models/message.dart';
import '../../../domain/models/project.dart';
import '../../../domain/models/question_option.dart';
import '../../../domain/models/settings.dart';
import '../../../services/llm_client.dart';
import '../../../services/search_service.dart';
import '../../../services/tool_definitions.dart';
import '../../../services/tool_executor.dart';
import 'conversation_context_builder.dart';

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

class ChatUsageEvent extends ChatStreamEvent {
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final int? cachedTokens;
  ChatUsageEvent({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    this.cachedTokens,
  });
}

class ChatStreamMixin {
  LlmClient? _llmClient;
  final SearchService _searchService;
  final ToolExecutor _toolExecutor;
  final ConversationContextBuilder _contextBuilder;

  ChatStreamMixin({
    LlmClient? llmClient,
    required SearchService searchService,
    required ToolExecutor toolExecutor,
    required ConversationContextBuilder contextBuilder,
  })  : _llmClient = llmClient,
        _searchService = searchService,
        _toolExecutor = toolExecutor,
        _contextBuilder = contextBuilder;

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
    int? maxHistoryTokens,
    List<MediaAttachment> currentUserMedia = const [],
  }) async {
    final docDisplayNames =
        await _contextBuilder.getDocumentDisplayNames(project);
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
      maxHistoryTokens: maxHistoryTokens,
      currentUserMedia: currentUserMedia,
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
      switch (event) {
        case TextTokenEvent(:final token, :final isReasoning):
          if (isReasoning) {
            yield '${AppConfig.thinkTag}$token${AppConfig.thinkEndTag}';
          } else {
            yield token;
          }
        case UsageEvent _:
          break;
        case ToolCallsEvent _:
          break;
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
    List<MediaAttachment> currentUserMedia = const [],
  }) async* {
    if (_llmClient == null) {
      throw Exception('API Key 未设置，请在设置中配置');
    }

    final model =
        defaultModel?.isNotEmpty == true ? defaultModel! : project.model;

    String? documentIndex;
    String? memoryContext;
    String? otherChatSummaries;
    int? maxHistoryTokens;

    if (contextInjectionEnabled) {
      final injections = await _contextBuilder.buildContextInjections(
        project: project,
        userMessage: userMessage,
        model: model,
        history: history,
        currentChatId: currentChatId,
      );
      documentIndex = injections.documentIndex;
      // TODO: memoryContext 和 otherChatSummaries 每次请求内容不同，
      // 导致 system prompt 前缀变化，DeepSeek 前缀缓存无法命中。
      // 后续需要将动态内容移到 prompt 末尾（user message 前），
      // 保持静态前缀不变以利用缓存。暂不注入。
      // memoryContext = injections.memoryContext;
      // otherChatSummaries = injections.otherChatSummaries;
      maxHistoryTokens = injections.maxHistoryTokens;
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
      maxHistoryTokens: maxHistoryTokens,
      currentUserMedia: currentUserMedia,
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
    var searchCallCount = 0;
    const maxSearchCalls = 2;

    for (var round = 0; round < maxRounds; round++) {
      var completedToolCalls = <CompletedToolCall>[];
      String? roundReasoning;
      String? roundText;
      var hasToolCalls = false;

      final roundTools = (searchCallCount >= maxSearchCalls)
          ? enabledTools.where((t) => t.function?.name != 'web_search').toList()
          : enabledTools;

      await for (final event in _llmClient!.chatStream(
        messages: currentMessages,
        model: model,
        tools: roundTools,
        temperature: project.temperature,
        deepThinkingEnabled: deepThinkingEnabled,
      )) {
        switch (event) {
          case TextTokenEvent(:final token, :final isReasoning):
            yield ChatTextEvent(token, isReasoning: isReasoning);
          case UsageEvent(
              :final promptTokens,
              :final completionTokens,
              :final totalTokens,
              :final cachedTokens
            ):
            yield ChatUsageEvent(
              promptTokens: promptTokens,
              completionTokens: completionTokens,
              totalTokens: totalTokens,
              cachedTokens: cachedTokens,
            );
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

      for (final tc in completedToolCalls) {
        if (tc.name == 'web_search') {
          searchCallCount++;
        }
      }

      yield ChatToolCallsStartedEvent(completedToolCalls);

      final execStart = DateTime.now();
      final results = await _toolExecutor.execute(project, completedToolCalls);
      final execElapsed = DateTime.now().difference(execStart);
      for (final r in results) {
        yield ChatToolCallCompletedEvent(
          r.toolCallId,
          r.toSummary(execElapsed),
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
