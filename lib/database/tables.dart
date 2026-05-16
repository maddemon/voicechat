class Projects {
  final String id;
  final String name;
  final String systemPrompt;
  final String model;
  final double temperature;
  final DateTime createdAt;
  final DateTime updatedAt;

  Projects({
    required this.id,
    required this.name,
    required this.systemPrompt,
    required this.model,
    required this.temperature,
    required this.createdAt,
    required this.updatedAt,
  });
}

class Messages {
  final String id;
  final String projectId;
  final String role;
  final String content;
  final DateTime timestamp;
  final String? audioPath;

  Messages({
    required this.id,
    required this.projectId,
    required this.role,
    required this.content,
    required this.timestamp,
    this.audioPath,
  });
}

class Settings {
  final String key;
  final String value;

  Settings({
    required this.key,
    required this.value,
  });
}