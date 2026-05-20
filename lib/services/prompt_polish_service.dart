import 'package:dio/dio.dart';
import '../config/app_config.dart';

class PromptPolishService {
  final Dio _dio;
  final String _apiKey;

  PromptPolishService({required String apiKey, Dio? dio})
      : _apiKey = apiKey,
        _dio = dio ??
            Dio(BaseOptions(
              baseUrl: AppConfig.deepseekBaseUrl,
              connectTimeout: const Duration(seconds: 30),
              receiveTimeout: const Duration(seconds: 60),
            ));

  Future<String> polish(String prompt) async {
    if (_apiKey.isEmpty) {
      throw Exception('请先在设置中配置 API Key');
    }

    final response = await _dio.post(
      '/chat/completions',
      options: Options(headers: {
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
      }),
      data: {
        'model': 'deepseek-v4-flash',
        'messages': [
          {
            'role': 'system',
            'content':
                '你是一个专业的提示词优化专家。请优化用户提供的 System Prompt，使其更清晰、结构化且专业。直接返回优化后的内容，不要包含任何解释或额外的对话。'
          },
          {'role': 'user', 'content': prompt}
        ],
        'stream': false,
        'temperature': 0.7,
      },
    );

    return response.data['choices']?[0]?['message']?['content'] ?? prompt;
  }
}
