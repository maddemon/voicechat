import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../data/models/xunfei_asr_response.dart';

/// 讯飞语音听写WebSocket API服务
/// 文档：https://www.xfyun.cn/doc/asr/voicedictation/API.html
class AsrService {
  String _appId;
  String _apiKey;
  String _apiSecret;
  final String _host = 'iat-api.xfyun.cn';
  final String _path = '/v2/iat';

  AsrService({
    String appId = '',
    String apiKey = '',
    String apiSecret = '',
  })  : _appId = appId,
        _apiKey = apiKey,
        _apiSecret = apiSecret;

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

  /// 识别音频文件（WebSocket流式接口）
  /// [audioFilePath] 音频文件路径，必须是16k采样率、16bit、单声道的PCM或WAV格式
  /// 返回识别后的文本
  Future<String> recognize(String audioFilePath) async {
    if (!isConfigured) {
      throw Exception('ASR 未配置，请在设置中填写讯飞 API 凭证');
    }

    debugPrint('ASR配置检查 - AppId: $_appId');

    final audioFile = File(audioFilePath);
    if (!await audioFile.exists()) {
      throw Exception('音频文件不存在: $audioFilePath');
    }

    // 读取音频文件
    final audioBytes = await audioFile.readAsBytes();
    final audioBase64 = base64Encode(audioBytes);

    // 构建WebSocket URL（带鉴权参数）
    final url = _buildWebSocketUrl();
    debugPrint('ASR WebSocket URL: $url');

    try {
      // 连接WebSocket
      final channel = WebSocketChannel.connect(Uri.parse(url));
      final stream = channel.stream;

      final StringBuffer resultBuffer = StringBuffer();
      final Completer<String> completer = Completer<String>();

      // 监听响应
      stream.listen(
        (data) {
          debugPrint('ASR收到数据: $data');
          try {
            final responseData = jsonDecode(data) as Map<String, dynamic>;
            final parsed = XunfeiAsrResponse.fromJson(responseData);

            if (parsed.isSuccess) {
              // 提取识别文本
              final text = parsed.recognizedText;
              if (text != null && text.isNotEmpty) {
                debugPrint('ASR识别文本: $text');
                resultBuffer.write(text);
              }

              // 检查是否结束
              if (responseData['data'] != null &&
                  responseData['data']['status'] == 2) {
                if (!completer.isCompleted) {
                  debugPrint('ASR识别完成: ${resultBuffer.toString()}');
                  completer.complete(resultBuffer.toString());
                }
              }
            } else {
              // 错误
              if (!completer.isCompleted) {
                completer.completeError(
                  Exception('ASR 识别失败: ${parsed.message} (code: ${parsed.code})'),
                );
              }
            }
          } catch (e, stackTrace) {
            debugPrint('ASR解析响应失败: $e');
            debugPrint('堆栈: $stackTrace');
            if (!completer.isCompleted) {
              completer.completeError(Exception('ASR 响应解析失败: $e'));
            }
          }
        },
        onError: (error) {
          debugPrint('ASR WebSocket错误: $error');
          if (!completer.isCompleted) {
            completer.completeError(Exception('ASR WebSocket错误: $error'));
          }
        },
        onDone: () {
          debugPrint('ASR WebSocket连接关闭');
          if (!completer.isCompleted) {
            // 连接关闭但没有收到结束标志
            completer.complete(resultBuffer.toString());
          }
        },
      );

      // 发送第一帧（握手帧）
      await _sendFirstFrame(channel);

      // 发送音频数据帧
      await _sendAudioFrames(channel, audioBase64);

      // 等待结果（设置超时）
      final result = await completer.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          throw Exception('ASR 识别超时');
        },
      );

      await channel.sink.close();
      return result;
    } catch (e) {
      debugPrint('ASR请求异常: $e');
      rethrow;
    }
  }

  /// 构建带鉴权参数的WebSocket URL
  String _buildWebSocketUrl() {
    final ts = _getRfc1123Date();
    final authorization = _buildAuthorization(ts);

    final uri = Uri(
      scheme: 'wss',
      host: _host,
      path: _path,
      queryParameters: {
        'authorization': authorization,
        'date': ts,
        'host': _host,
      },
    );

    return uri.toString();
  }

  /// 获取RFC1123格式的日期
  String _getRfc1123Date() {
    final now = DateTime.now().toUtc();
    // 格式：Wed, 10 Jul 2019 07:35:43 GMT
    return _formatRfc1123(now);
  }

  /// 格式化日期为RFC1123格式
  String _formatRfc1123(DateTime dateTime) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];

    final weekday = weekdays[dateTime.weekday - 1];
    final day = dateTime.day.toString().padLeft(2, '0');
    final month = months[dateTime.month - 1];
    final year = dateTime.year;
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final second = dateTime.second.toString().padLeft(2, '0');

    return '$weekday, $day $month $year $hour:$minute:${second}GMT';
  }

  /// 构建Authorization参数
  String _buildAuthorization(String date) {
    // 1. 构建signature_origin
    final signatureOrigin = 'host: $_host\ndate: $date\nGET $_path HTTP/1.1';
    debugPrint('ASR signature_origin: $signatureOrigin');

    // 2. 计算签名
    final hmacSha256 = Hmac(sha256, utf8.encode(_apiSecret));
    final signatureSha = hmacSha256.convert(utf8.encode(signatureOrigin));
    final signature = base64Encode(signatureSha.bytes);
    debugPrint('ASR signature: $signature');

    // 3. 构建authorization_origin
    final authorizationOrigin =
        'api_key="$_apiKey", algorithm="hmac-sha256", headers="host date request-line", signature="$signature"';

    // 4. Base64编码
    final authorization = base64Encode(utf8.encode(authorizationOrigin));
    debugPrint('ASR authorization: $authorization');

    return authorization;
  }

  /// 发送第一帧（握手帧）
  Future<void> _sendFirstFrame(WebSocketChannel channel) async {
    final frame = {
      'common': {
        'app_id': _appId,
      },
      'business': {
        'language': 'zh_cn',
        'domain': 'iat',
        'accent': 'mandarin',
        'ptt': 1, // 开启标点符号
      },
      'data': {
        'status': 0,
        'format': 'audio/L16;rate=16000',
        'encoding': 'raw',
        'audio': '', // 第一帧不包含音频数据
      },
    };

    final jsonStr = jsonEncode(frame);
    debugPrint('ASR发送第一帧: $jsonStr');
    channel.sink.add(jsonStr);
  }

  /// 发送音频数据帧
  Future<void> _sendAudioFrames(
      WebSocketChannel channel, String audioBase64) async {
    // 每帧发送1280字节（对应40ms音频）
    const frameSize = 1280;
    final audioBytes = base64Decode(audioBase64);
    final totalFrames = (audioBytes.length / frameSize).ceil();

    for (int i = 0; i < totalFrames; i++) {
      final start = i * frameSize;
      final end = (start + frameSize) > audioBytes.length
          ? audioBytes.length
          : (start + frameSize);
      final frameBytes = audioBytes.sublist(start, end);
      final frameBase64 = base64Encode(frameBytes);

      final isLastFrame = (i == totalFrames - 1);
      final frame = {
        'data': {
          'status': isLastFrame ? 2 : 1,
          'format': 'audio/L16;rate=16000',
          'encoding': 'raw',
          'audio': frameBase64,
        },
      };

      final jsonStr = jsonEncode(frame);
      channel.sink.add(jsonStr);

      // 等待40ms
      await Future.delayed(const Duration(milliseconds: 40));
    }
  }
}
