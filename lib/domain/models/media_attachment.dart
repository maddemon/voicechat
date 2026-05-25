import 'dart:convert';
import 'dart:typed_data';

class MediaAttachment {
  final String type;
  final String data;
  final String? mediaType;
  final String? filename;

  const MediaAttachment({
    required this.type,
    required this.data,
    this.mediaType,
    this.filename,
  });

  Uint8List? get bytes {
    try {
      return base64Decode(data);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'data': data,
        if (mediaType != null) 'mediaType': mediaType,
        if (filename != null) 'filename': filename,
      };

  factory MediaAttachment.fromJson(Map<String, dynamic> json) =>
      MediaAttachment(
        type: json['type'] as String,
        data: json['data'] as String,
        mediaType: json['mediaType'] as String?,
        filename: json['filename'] as String?,
      );
}
