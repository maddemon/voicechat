import 'package:uuid/uuid.dart';

class Chat {
  final String id;
  final String? projectId;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;

  Chat({
    String? id,
    this.projectId,
    String? title,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : id = id ?? const Uuid().v4(),
        title = title ?? '新对话',
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  Chat copyWith({
    String? id,
    String? Function()? projectId,
    String? title,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Chat(
      id: id ?? this.id,
      projectId: projectId != null ? projectId() : this.projectId,
      title: title ?? this.title,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}