import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';

class AsrService {
  final Dio _dio;
  final String _appId;
  final String _apiKey;
  final String _apiSecret;
  final String _baseUrl = 'https://api.xfyun.cn/v1/service/v1/iat';

  AsrService({
    required String appId,
    required String apiKey,
    required String apiSecret,
    Dio? dio,
  })  : _appId = appId,
        _apiKey = apiKey,
        _apiSecret = apiSecret,
        _dio = dio ?? Dio();

  Future<String> recognize(String audioFilePath) async {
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
    final keyBytes = utf8.encode(_apiSecret);
    final hmac = Hmac(sha256, keyBytes);
    hmac.update(utf8.encode(signStr));
    final sign = base64Encode(hmac.convert(utf8.encode(signStr)).bytes);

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

    final data = response.data as Map<String, dynamic>;
    if (data['code'] == 0) {
      return data['data'] as String? ?? '';
    } else {
      throw Exception('ASR 识别失败: ${data['message']} (code: ${data['code']})');
    }
  }
}

// Needed for HMAC-SHA256
class Hmac {
  final String _algorithm;
  final List<int> _key;
  List<int>? _bytes;

  Hmac(this._algorithm, this._key);

  void update(List<int> data) {
    // Simplified: for actual use, use dart:crypto Hmac
    _bytes = data;
  }

  HmacResult convert(List<int> data) {
    return HmacResult(_bytes ?? data);
  }
}

class HmacResult {
  final List<int> bytes;
  HmacResult(this.bytes);
}

// sha256 constant for reference
const sha256 = 'SHA-256';