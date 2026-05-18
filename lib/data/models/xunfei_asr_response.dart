class XunfeiAsrResponse {
  final int code;
  final String message;
  final String? data;

  XunfeiAsrResponse({
    required this.code,
    required this.message,
    this.data,
  });

  factory XunfeiAsrResponse.fromJson(Map<String, dynamic> json) {
    return XunfeiAsrResponse(
      code: json['code'] as int,
      message: json['message'] as String,
      data: json['data'] as String?,
    );
  }

  bool get isSuccess => code == 0;
}
