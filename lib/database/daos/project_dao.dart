import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:drift/drift.dart';

import '../database.dart';
import '../../domain/models/project.dart';
import '../../domain/models/scene_template.dart';

class ProjectDao {
  final AppDatabase _db;

  ProjectDao(this._db);

  Future<Project> create(CreateProjectInput input) async {
    final now = DateTime.now();
    final id = const Uuid().v4();
    final sceneType = input.sceneType;
    final promptFieldsJson =
        input.promptFields.isNotEmpty ? jsonEncode(input.promptFields) : null;

    await _db.into(_db.projects).insert(
          ProjectsCompanion.insert(
            id: id,
            name: input.name,
            systemPrompt: input.systemPrompt ?? '',
            model: input.model ?? 'deepseek-v4-flash',
            temperature: input.temperature ?? 0.7,
            sceneType: Value(sceneType),
            promptFieldsJson: promptFieldsJson != null
                ? Value(promptFieldsJson)
                : const Value.absent(),
            updatedAt: now,
            createdAt: now,
          ),
        );

    return Project(
      id: id,
      name: input.name,
      systemPrompt: input.systemPrompt ?? '',
      model: input.model ?? 'deepseek-v4-flash',
      temperature: input.temperature ?? 0.7,
      sceneType: sceneType,
      promptFields: input.promptFields,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<Project> createWithId(Project project) async {
    final promptFieldsJson = project.promptFields.isNotEmpty
        ? jsonEncode(project.promptFields)
        : null;

    await _db.into(_db.projects).insert(
          ProjectsCompanion.insert(
            id: project.id,
            name: project.name,
            systemPrompt: project.systemPrompt,
            model: project.model,
            temperature: project.temperature,
            sceneType: Value(project.sceneType),
            promptFieldsJson: promptFieldsJson != null
                ? Value(promptFieldsJson)
                : const Value.absent(),
            updatedAt: project.updatedAt,
            createdAt: project.createdAt,
          ),
        );
    return project;
  }

  Future<List<Project>> getAll() async {
    final rows = await _db.select(_db.projects).get();
    return rows.map(_toDomain).toList();
  }

  Future<Project?> getById(String id) async {
    final rows =
        await (_db.select(_db.projects)..where((t) => t.id.equals(id))).get();
    if (rows.isEmpty) return null;
    return _toDomain(rows.first);
  }

  Future<void> update(
    String id, {
    String? name,
    String? systemPrompt,
    String? summary,
    String? model,
    double? temperature,
    List<String>? documents,
    SceneType? sceneType,
    Map<String, String>? promptFields,
  }) async {
    final now = DateTime.now();
    await (_db.update(_db.projects)..where((t) => t.id.equals(id))).write(
      ProjectsCompanion(
        name: name != null ? Value(name) : const Value.absent(),
        systemPrompt:
            systemPrompt != null ? Value(systemPrompt) : const Value.absent(),
        summary: summary != null ? Value(summary) : const Value.absent(),
        model: model != null ? Value(model) : const Value.absent(),
        temperature:
            temperature != null ? Value(temperature) : const Value.absent(),
        documentsJson: documents != null
            ? Value(jsonEncode(documents))
            : const Value.absent(),
        sceneType: sceneType != null ? Value(sceneType) : const Value.absent(),
        promptFieldsJson: promptFields != null
            ? Value(promptFields.isNotEmpty ? jsonEncode(promptFields) : null)
            : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> updateSummary(String id, String summary) async {
    await update(id, summary: summary);
  }

  Future<void> delete(String id) async {
    await (_db.delete(_db.projects)..where((t) => t.id.equals(id))).go();
  }

  Future<void> deleteCascade(String id) async {
    final chats = await (_db.select(_db.chats)
          ..where((t) => t.projectId.equals(id)))
        .get();
    for (final chat in chats) {
      await (_db.delete(_db.messages)..where((t) => t.chatId.equals(chat.id)))
          .go();
    }
    await (_db.delete(_db.chats)..where((t) => t.projectId.equals(id))).go();
    await delete(id);
  }

  Project _toDomain(ProjectRow row) {
    List<String> documents = [];
    if (row.documentsJson != null && row.documentsJson!.isNotEmpty) {
      final parsed = jsonDecode(row.documentsJson!);
      if (parsed is List) {
        documents = parsed.cast<String>();
      }
    }

    Map<String, String> promptFields = {};
    if (row.promptFieldsJson != null && row.promptFieldsJson!.isNotEmpty) {
      final parsed = jsonDecode(row.promptFieldsJson!);
      if (parsed is Map) {
        promptFields = Map<String, String>.from(parsed);
      }
    }

    return Project(
      id: row.id,
      name: row.name,
      systemPrompt: row.systemPrompt,
      summary: row.summary ?? '',
      model: row.model,
      temperature: row.temperature,
      documents: documents,
      sceneType: row.sceneType,
      promptFields: promptFields,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}
