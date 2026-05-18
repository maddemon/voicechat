import 'dart:convert';
import 'package:dio/dio.dart';
import '../data/models/tool_call.dart';

class LlmService {
  final Dio _dio;
  final String _apiKey;
  final String _baseUrl;

  LlmService({
    required String apiKey,
    String baseUrl = 'https://api.deepseek.com/v1',
    Dio? dio,
  })  : _apiKey = apiKey,
        _baseUrl = baseUrl,
        _dio = dio ?? Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 30),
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
    String model = 'deepseek-chat',
    double temperature = 0.7,
  }) async* {
    final response = await _dio.post(
      '/chat/completions',
      options: Options(
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        responseType: ResponseType.stream,
      ),
      data: {
        'model': model,
        'messages': messages,
        'stream': true,
        'temperature': temperature,
      },
    );

    final stream = response.data.stream as Stream<List<int>>;
    String buffer = '';

    await for (final chunk in stream) {
      buffer += utf8.decode(chunk);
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
          if (content != null && content.isNotEmpty) {
            yield content;
          }
        } catch (e) {
          debugPrint('SSE 数据解析异常: $e, 原始数据: $data');
        }
      }
    }
  }

  void debugPrint(String message) {
    // ignore: avoid_print
    print(message);
  }

  Future<String> chatSync({
    required List<Map<String, String>> messages,
    String model = 'deepseek-chat',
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
    String model = 'deepseek-chat',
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
        'tools': tools,
      },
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

    return toolCalls.map((tc) => ToolCall.fromJson(tc as Map<String, dynamic>)).toList();
  }
}