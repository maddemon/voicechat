import 'package:uuid/uuid.dart';

enum MemoryType {
  profile,
  fact,
  preference,
  summary,
  insight,
  favorite;

  static MemoryType fromString(String value) {
    return MemoryType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MemoryType.fact,
    );
  }
}

enum MemorySource {
  chatSummary,
  userNote,
  document,
  userFavorite;

  static MemorySource fromString(String value) {
    return MemorySource.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MemorySource.chatSummary,
    );
  }

  String get dbName {
    switch (this) {
      case MemorySource.chatSummary:
        return 'chat_summary';
      case MemorySource.userNote:
        return 'user_note';
      case MemorySource.document:
        return 'document';
      case MemorySource.userFavorite:
        return 'user_favorite';
    }
  }
}

class Memory {
  final String id;
  final String? projectId;
  final MemoryType type;
  final String content;
  final String? keywords;
  final MemorySource source;
  final String? sourceId;
  final double importance;
  final DateTime createdAt;
  final DateTime lastAccessedAt;

  Memory({
    String? id,
    this.projectId,
    required this.type,
    required this.content,
    this.keywords,
    required this.source,
    this.sourceId,
    this.importance = 0.5,
    DateTime? createdAt,
    DateTime? lastAccessedAt,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now(),
        lastAccessedAt = lastAccessedAt ?? DateTime.now();

  Memory copyWith({
    String? projectId,
    MemoryType? type,
    String? content,
    String? keywords,
    MemorySource? source,
    String? sourceId,
    double? importance,
    DateTime? lastAccessedAt,
  }) {
    return Memory(
      id: id,
      projectId: projectId ?? this.projectId,
      type: type ?? this.type,
      content: content ?? this.content,
      keywords: keywords ?? this.keywords,
      source: source ?? this.source,
      sourceId: sourceId ?? this.sourceId,
      importance: importance ?? this.importance,
      createdAt: createdAt,
      lastAccessedAt: lastAccessedAt ?? this.lastAccessedAt,
    );
  }
}
