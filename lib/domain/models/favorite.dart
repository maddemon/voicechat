import 'package:uuid/uuid.dart';

class Favorite {
  final String id;
  final String? projectId;
  final String summary;
  final String content;
  final String? sourceMessageId;
  final DateTime createdAt;

  Favorite({
    String? id,
    this.projectId,
    required this.summary,
    required this.content,
    this.sourceMessageId,
    DateTime? createdAt,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now();

  Favorite copyWith({
    String? projectId,
    String? summary,
    String? content,
    String? sourceMessageId,
  }) {
    return Favorite(
      id: id,
      projectId: projectId ?? this.projectId,
      summary: summary ?? this.summary,
      content: content ?? this.content,
      sourceMessageId: sourceMessageId ?? this.sourceMessageId,
      createdAt: createdAt,
    );
  }
}
