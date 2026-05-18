/// 讯飞ASR响应模型
/// 用于解析WebSocket流式接口返回的数据
class XunfeiAsrResponse {
  final int code;
  final String message;
  final Map<String, dynamic>? data;

  XunfeiAsrResponse({
    required this.code,
    required this.message,
    this.data,
  });

  factory XunfeiAsrResponse.fromJson(Map<String, dynamic> json) {
    // 兼容处理 code 字段（可能是 int 或 String）
    final rawCode = json['code'];
    final int code;
    if (rawCode is int) {
      code = rawCode;
    } else if (rawCode is String) {
      code = int.tryParse(rawCode) ?? -1;
    } else {
      code = -1;
    }

    return XunfeiAsrResponse(
      code: code,
      message: json['message'] as String? ?? '',
      data: json['data'] as Map<String, dynamic>?,
    );
  }

  /// 是否成功
  bool get isSuccess => code == 0;

  /// 从 data.result.ws 中提取识别文本
  String? get recognizedText {
    if (data == null) return null;

    final result = data!['result'];
    if (result == null) return null;

    final ws = result['ws'] as List<dynamic>?;
    if (ws == null || ws.isEmpty) return null;

    // 拼接所有识别结果
    final buffer = StringBuffer();
    for (final item in ws) {
      if (item is Map<String, dynamic>) {
        final cw = item['cw'] as List<dynamic>?;
        if (cw != null && cw.isNotEmpty) {
          // 取第一个候选词
          final first = cw[0] as Map<String, dynamic>;
          final word = first['w'] as String?;
          if (word != null && word.isNotEmpty) {
            buffer.write(word);
          }
        }
      }
    }

    return buffer.toString();
  }
}
