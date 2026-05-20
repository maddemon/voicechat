import 'package:uuid/uuid.dart';

class Chat {
  final String id;
  final String? projectId;
  final String title;
  final String summary;
  final DateTime createdAt;
  final DateTime updatedAt;

  Chat({
    String? id,
    this.projectId,
    String? title,
    String? summary,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : id = id ?? const Uuid().v4(),
        title = title ?? '新对话',
        summary = summary ?? '',
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  Chat copyWith({
    String? id,
    String? Function()? projectId,
    String? title,
    String? summary,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Chat(
      id: id ?? this.id,
      projectId: projectId != null ? projectId() : this.projectId,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
