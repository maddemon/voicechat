import 'dart:convert';
import 'dart:developer' as dev;

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../data/models/tool_call.dart';
import '../utils/error_handler.dart';

class LlmService {
  final Dio _dio;
  String _apiKey;
  final String _baseUrl;

  LlmService({
    required String apiKey,
    String? baseUrl,
    Dio? dio,
  })  : _apiKey = apiKey,
        _baseUrl = baseUrl ?? AppConfig.deepseekBaseUrl,
        _dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl ?? AppConfig.deepseekBaseUrl,
              connectTimeout:
                  const Duration(milliseconds: AppConfig.llmStreamTimeout),
              receiveTimeout:
                  const Duration(milliseconds: AppConfig.llmStreamTimeout),
            ));

  /// 更新 API Key，复用 Dio 实例避免连接泄漏
  void updateApiKey(String apiKey) {
    _apiKey = apiKey;
  }

  LlmService copyWith({String? apiKey}) {
    return LlmService(apiKey: apiKey ?? _apiKey, baseUrl: _baseUrl);
  }

  Stream<String> chatStream({
    required List<Map<String, Object?>> messages,
    String model = 'deepseek-v4-flash',
    double temperature = 0.7,
    bool deepThinkingEnabled = false,
  }) async* {
    final Map<String, Object?> requestData = {
      'model': model,
      'messages': messages,
      'stream': true,
    };

    if (deepThinkingEnabled) {
      requestData['reasoning_effort'] = 'high';
      requestData['extra_body'] = <String, Object>{
        'thinking': <String, Object>{'type': 'enabled'},
      };
      dev.log(
          '[LLM] Deep thinking enabled, request has reasoning_effort: ${requestData.containsKey('reasoning_effort')}',
          name: 'DeepThinking');
    } else {
      requestData['temperature'] = temperature;
    }

    dev.log('[LLM] Full request: ${jsonEncode(requestData)}',
        name: 'DeepThinking');
    dev.log('[LLM] Using model: $model, deepThinking: $deepThinkingEnabled',
        name: 'Debug');

    final response = await _dio.post(
      '/chat/completions',
      options: Options(
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        responseType: ResponseType.stream,
      ),
      data: requestData,
    );

    final stream = response.data.stream as Stream<List<int>>;
    String buffer = '';

    await for (final chunk in stream) {
      buffer += utf8.decode(chunk, allowMalformed: true);
      final lines = buffer.split('\n');
      buffer = lines.removeLast();

      for (final line in lines) {
        if (!line.startsWith('data: ')) continue;
        final data = line.substring(6).trim();
        if (data == '[DONE]') return;

        try {
          final json = jsonDecode(data) as Map<String, dynamic>;
          final delta = json['choices']?[0]?['delta'] as Map<String, dynamic>?;
          final content = delta?['content'] as String?;
          final reasoningContentRaw = delta?['reasoning_content'];
          final reasoningContent = (reasoningContentRaw is String &&
                  reasoningContentRaw.isNotEmpty &&
                  reasoningContentRaw != 'null')
              ? reasoningContentRaw
              : null;
          //dev.log(
          //    '[LLM] delta: content="${content ?? 'null'}", reasoning="${reasoningContent ?? 'null'}"',
          //    name: 'DeepThinking');

          // 优先输出 reasoning_content（思考阶段）
          if (reasoningContent != null) {
            yield '<think>$reasoningContent</think>';
          }
          // 然后输出 content（回答阶段）
          // 注意：即使 reasoningContent 不为 null，也要输出 content，避免丢失数据
          if (content != null && content.isNotEmpty) {
            yield content;
          }
        } catch (e, stackTrace) {
          ErrorHandler.handleError(e, stackTrace);
        }
      }
    }
  }

  Future<String> chatSync({
    required List<Map<String, Object?>> messages,
    String model = 'deepseek-v4-flash',
    double temperature = 0.7,
  }) async {
    final response = await _dio.post(
      '/chat/completions',
      options: Options(headers: {
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
      }),
      data: {
        'model': model,
        'messages': messages,
        'stream': false,
        'temperature': temperature,
      },
    );
    return response.data['choices']?[0]?['message']?['content'] ?? '';
  }

  Future<Map<String, dynamic>> chatWithTools({
    required List<Map<String, Object?>> messages,
    required List<Map<String, dynamic>> tools,
    String model = 'deepseek-v4-flash',
    double temperature = 0.7,
    bool deepThinkingEnabled = false,
  }) async {
    final hasTools = tools.isNotEmpty;
    final canUseDeepThinking = deepThinkingEnabled && !hasTools;
    final requestData = <String, Object?>{
      'model': model,
      'messages': messages,
      'stream': false,
    };

    if (hasTools) {
      requestData['tools'] = tools;
    }

    if (canUseDeepThinking) {
      requestData['reasoning_effort'] = 'high';
      requestData['extra_body'] = {
        'thinking': {'type': 'enabled'},
      };
    } else {
      requestData['temperature'] = temperature;
    }

    dev.log('[LLM] chatWithTools request: ${jsonEncode(requestData)}',
        name: 'Debug');

    final response = await _dio.post(
      '/chat/completions',
      options: Options(headers: {
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
      }),
      data: requestData,
    );
    if (response.data is! Map<String, dynamic>) {
      throw Exception('API 返回格式异常: 期望 Map，实际为 ${response.data.runtimeType}');
    }
    return response.data as Map<String, dynamic>;
  }

  List<ToolCall> parseToolCalls(Map<String, dynamic> response) {
    final choice = response['choices']?[0];
    final finishReason = choice?['finish_reason'];
    if (finishReason != 'tool_calls') return [];

    final toolCalls = choice?['message']?['tool_calls'] as List?;
    if (toolCalls == null) return [];

    return toolCalls
        .map((tc) => ToolCall.fromJson(tc as Map<String, dynamic>))
        .toList();
  }
}
