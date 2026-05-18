import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:voicechat_app/services/asr_service.dart';

import 'asr_service_test.mocks.dart';

@GenerateMocks([Dio])
void main() {
  group('AsrService 测试', () {
    late MockDio mockDio;
    late AsrService asrService;

    setUp(() {
      mockDio = MockDio();
      asrService = AsrService(
        appId: 'test_app_id',
        apiKey: 'test_api_key',
        apiSecret: 'test_api_secret',
        dio: mockDio,
      );
    });

    test('isConfigured 应在所有凭证都有值时返回 true', () {
      expect(asrService.isConfigured, true);
    });

    test('isConfigured 应在凭证为空时返回 false', () {
      final service = AsrService();
      expect(service.isConfigured, false);
    });

    test('updateCredentials 应更新凭证', () {
      final service = AsrService();
      expect(service.isConfigured, false);

      service.updateCredentials(
        appId: 'new_app_id',
        apiKey: 'new_api_key',
        apiSecret: 'new_api_secret',
      );

      expect(service.isConfigured, true);
    });

    test('recognize 应在未配置时返回空字符串', () async {
      final service = AsrService();
      final result = await service.recognize('test.wav');
      expect(result, '');
    });

    test('recognize 应在音频文件不存在时抛出异常', () async {
      expect(
        () => asrService.recognize('non_existent.wav'),
        throwsA(isA<Exception>()),
      );
    });

    test('recognize 应成功识别音频', () async {
      // TODO: 需要创建临时音频文件并 mock Dio 响应
      // 由于需要文件系统操作，这个测试较为复杂
      // 建议使用集成测试或使用 mock 文件系统
    });
  });
}
