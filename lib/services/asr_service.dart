import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../data/models/xunfei_asr_response.dart';

class AsrService {
  final Dio _dio;
  String _appId;
  String _apiKey;
  String _apiSecret;
  final String _baseUrl = AppConfig.xunfeiAsrBaseUrl;

  AsrService({
    String appId = '',
    String apiKey = '',
    String apiSecret = '',
    Dio? dio,
  })  : _appId = appId,
        _apiKey = apiKey,
        _apiSecret = apiSecret,
        _dio = dio ?? Dio();

  bool get isConfigured =>
      _appId.isNotEmpty && _apiKey.isNotEmpty && _apiSecret.isNotEmpty;

  void updateCredentials({
    required String appId,
    required String apiKey,
    required String apiSecret,
  }) {
    _appId = appId;
    _apiKey = apiKey;
    _apiSecret = apiSecret;
  }

  Future<String> recognize(String audioFilePath) async {
    if (!isConfigured) return '';
    final audioFile = File(audioFilePath);
    if (!await audioFile.exists()) {
      throw Exception('音频文件不存在: $audioFilePath');
    }

    final audioBytes = await audioFile.readAsBytes();
    final audioBase64 = base64Encode(audioBytes);

    final curTime = (DateTime.now().millisecondsSinceEpoch / 1000).round().toString();
    final param = jsonEncode({
      'engine_type': 'sms16k',
      'aue': 'wav',
    });
    final paramBase64 = base64Encode(utf8.encode(param));

    final signStr = '$_apiKey$curTime$paramBase64';
    final hmacSha256 = Hmac(sha256, utf8.encode(_apiSecret));
    final sign = base64Encode(hmacSha256.convert(utf8.encode(signStr)).bytes);

    final response = await _dio.post(
      _baseUrl,
      options: Options(headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
      }),
      data: {
        'app_id': _appId,
        'audio': audioBase64,
        'param': paramBase64,
        'signature': sign,
        'ts': curTime,
      },
    );

    if (response.data is! Map<String, dynamic>) {
      throw Exception('ASR 响应格式异常: 期望 Map，实际为 ${response.data.runtimeType}');
    }
    final parsed = XunfeiAsrResponse.fromJson(response.data as Map<String, dynamic>);
    if (parsed.isSuccess) {
      return parsed.data ?? '';
    } else {
      throw Exception('ASR 识别失败: ${parsed.message} (code: ${parsed.code})');
    }
  }
}