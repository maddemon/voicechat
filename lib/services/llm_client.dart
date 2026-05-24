import 'dart:developer' as dev;

import 'package:openai_dart/openai_dart.dart' as oai;

import '../config/app_config.dart';
import '../utils/error_handler.dart';

sealed class StreamEvent {}

class TextTokenEvent extends StreamEvent {
  final String token;
  final bool isReasoning;
  TextTokenEvent(this.token, {this.isReasoning = false});
}

class ToolCallsEvent extends StreamEvent {
  final List<CompletedToolCall> toolCalls;
  final String? reasoningContent;
  final String? textContent;
  ToolCallsEvent(this.toolCalls, {this.reasoningContent, this.textContent});
}

class UsageEvent extends StreamEvent {
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final int? cachedTokens;
  UsageEvent({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    this.cachedTokens,
  });
}

class CompletedToolCall {
  final String id;
  final String name;
  final String arguments;
  CompletedToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });
}

abstract class LlmClientBase {
  Stream<StreamEvent> chatStream({
    required List<oai.ChatMessage> messages,
    required String model,
    List<oai.Tool>? tools,
    double? temperature,
    bool deepThinkingEnabled = false,
  });

  Future<String> chatSync({
    required List<oai.ChatMessage> messages,
    required String model,
    double temperature = 0.7,
  });

  void updateApiKey(String apiKey);
  void close();
}

class LlmClient implements LlmClientBase {
  oai.OpenAIClient _client;
  String _apiKey;
  final String _baseUrl;

  LlmClient({
    required String apiKey,
    String? baseUrl,
  })  : _apiKey = apiKey,
        _baseUrl = baseUrl ?? AppConfig.deepseekBaseUrl,
        _client = _createClient(apiKey, baseUrl ?? AppConfig.deepseekBaseUrl);

  static oai.OpenAIClient _createClient(String apiKey, String baseUrl) {
    return oai.OpenAIClient(
      config: oai.OpenAIConfig(
        baseUrl: baseUrl,
        authProvider: oai.ApiKeyProvider(apiKey),
        timeout: Duration(milliseconds: AppConfig.llmStreamTimeout),
        connectTimeout: const Duration(seconds: 30),
      ),
    );
  }

  @override
  void updateApiKey(String apiKey) {
    if (apiKey == _apiKey) return;
    _apiKey = apiKey;
    _client.close();
    _client = _createClient(apiKey, _baseUrl);
  }

  @override
  void close() {
    _client.close();
  }

  @override
  Stream<StreamEvent> chatStream({
    required List<oai.ChatMessage> messages,
    required String model,
    List<oai.Tool>? tools,
    double? temperature,
    bool deepThinkingEnabled = false,
  }) async* {
    final hasTools = tools != null && tools.isNotEmpty;

    final request = oai.ChatCompletionCreateRequest(
      model: model,
      messages: messages,
      tools: hasTools ? tools : null,
      temperature: deepThinkingEnabled ? null : temperature,
      reasoningEffort: deepThinkingEnabled ? oai.ReasoningEffort.high : null,
      streamOptions: oai.StreamOptions(includeUsage: true),
    );

    dev.log(
      '[LlmClient] stream: model=$model, '
      'deepThinking=$deepThinkingEnabled, '
      'tools=${hasTools ? tools.length : 0}',
      name: 'LlmClient',
    );

    oai.ChatStreamAccumulator? accumulator;
    try {
      final stream = _client.chat.completions.createStream(request);
      accumulator = oai.ChatStreamAccumulator();
      var prevReasoningLen = 0;

      await for (final event in stream) {
        accumulator.add(event);

        if (event.usage != null) {
          dev.log(
            '[LlmClient] cache: '
            'cached_tokens=${event.usage?.promptTokensDetails?.cachedTokens}',
            name: 'TokenDebug',
          );
        }

        final choices = event.choices;
        final textDelta = (choices != null && choices.isNotEmpty)
            ? choices.first.delta.content
            : null;
        if (textDelta != null && textDelta.isNotEmpty) {
          yield TextTokenEvent(textDelta, isReasoning: false);
        }

        final currentReasoning = accumulator.reasoningContent;
        if (currentReasoning.length > prevReasoningLen) {
          final delta = currentReasoning.substring(prevReasoningLen);
          prevReasoningLen = currentReasoning.length;
          yield TextTokenEvent(delta, isReasoning: true);
        }
      }
    } on oai.ApiException catch (e, stackTrace) {
      final usageEvent = _buildUsageEvent(accumulator?.usage);
      if (usageEvent != null) yield usageEvent;
      ErrorHandler.handleError(e, stackTrace);
      rethrow;
    } catch (e, stackTrace) {
      final usageEvent = _buildUsageEvent(accumulator?.usage);
      if (usageEvent != null) yield usageEvent;
      ErrorHandler.handleError(e, stackTrace);
      rethrow;
    }

    final usageEvent = _buildUsageEvent(accumulator?.usage);
    if (usageEvent != null) yield usageEvent;

    if (accumulator?.hasToolCalls ?? false) {
      yield ToolCallsEvent(
        accumulator!.toolCalls
            .map((tc) => CompletedToolCall(
                  id: tc.id,
                  name: tc.function.name,
                  arguments: tc.function.arguments,
                ))
            .toList(),
        reasoningContent: accumulator!.reasoningContent.isNotEmpty
            ? accumulator.reasoningContent
            : null,
        textContent: accumulator.toChatCompletion().text,
      );
    }
  }

  @override
  Future<String> chatSync({
    required List<oai.ChatMessage> messages,
    required String model,
    double temperature = 0.7,
  }) async {
    try {
      final response = await _client.chat.completions.create(
        oai.ChatCompletionCreateRequest(
          model: model,
          messages: messages,
          temperature: temperature,
        ),
      );
      return response.text ?? '';
    } on oai.ApiException catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace);
      rethrow;
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace);
      rethrow;
    }
  }
}

UsageEvent? _buildUsageEvent(oai.Usage? usage) {
  if (usage == null) return null;
  return UsageEvent(
    promptTokens: usage.promptTokens,
    completionTokens: usage.completionTokens ?? 0,
    totalTokens: usage.totalTokens,
    cachedTokens: usage.promptTokensDetails?.cachedTokens,
  );
}
