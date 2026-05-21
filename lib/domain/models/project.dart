import 'package:uuid/uuid.dart';

class Project {
  static const String defaultId = 'default';

  final String id;
  final String name;
  final String systemPrompt;
  final String summary;
  final String model;
  final double temperature;
  final List<String> documents;
  final bool isDefault;
  final DateTime createdAt;
  final DateTime updatedAt;

  Project({
    String? id,
    required this.name,
    this.systemPrompt = '',
    this.summary = '',
    this.model = 'deepseek-v4-flash',
    this.temperature = 0.7,
    this.documents = const [],
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : id = id ?? const Uuid().v4(),
        isDefault = id == defaultId,
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  Project copyWith({
    String? name,
    String? systemPrompt,
    String? summary,
    String? model,
    double? temperature,
    List<String>? documents,
  }) {
    return Project(
      id: id,
      name: name ?? this.name,
      systemPrompt: systemPrompt ?? this.systemPrompt,
      summary: summary ?? this.summary,
      model: model ?? this.model,
      temperature: temperature ?? this.temperature,
      documents: documents ?? this.documents,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    );
  }
}

class CreateProjectInput {
  final String name;
  final String? systemPrompt;
  final String? model;
  final double? temperature;

  CreateProjectInput({
    required this.name,
    this.systemPrompt,
    this.model,
    this.temperature,
  });
}
