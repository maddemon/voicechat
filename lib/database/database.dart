import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables.dart';
import '../domain/models/scene_template.dart';

part 'database.g.dart';

@DriftDatabase(tables: [
  Projects,
  Messages,
  Chats,
  FilterRules,
  DocumentMetas,
  Memories,
  Favorites,
  ProviderConfigs,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  void dispose() {
    close();
  }

  @override
  int get schemaVersion => 19;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
      },
      onUpgrade: (m, from, to) async {
        if (from == 1) {
          await m.createTable(chats);

          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN chat_id TEXT NOT NULL DEFAULT \'\'',
            );
          } catch (_) {}

          final existingProjects = await select(projects).get();
          for (final project in existingProjects) {
            final chatId = const Uuid().v4();
            final now = DateTime.now().toIso8601String();
            await customStatement(
              'INSERT INTO chats (id, project_id, title, created_at, updated_at) VALUES (?, ?, ?, ?, ?)',
              [chatId, project.id, '对话 1', now, now],
            );
            await customStatement(
              'UPDATE messages SET chat_id = ? WHERE project_id = ?',
              [chatId, project.id],
            );
          }
        }
        if (from <= 2) {
          try {
            await customStatement(
              'ALTER TABLE chats ADD COLUMN summary TEXT DEFAULT \'\'',
            );
          } catch (_) {}
          try {
            await customStatement(
              'ALTER TABLE projects ADD COLUMN summary TEXT DEFAULT \'\'',
            );
          } catch (_) {}
        }
        if (from <= 3) {
          try {
            await customStatement(
              'CREATE TABLE IF NOT EXISTS messages_new ('
              'id TEXT NOT NULL, '
              'chat_id TEXT NOT NULL, '
              'role TEXT NOT NULL, '
              'content TEXT NOT NULL, '
              'timestamp TEXT NOT NULL, '
              'audio_path TEXT'
              ')',
            );
            await customStatement(
              'INSERT INTO messages_new SELECT id, chat_id, role, content, timestamp, audio_path FROM messages',
            );
            await customStatement('DROP TABLE IF EXISTS messages');
            await customStatement(
                'ALTER TABLE messages_new RENAME TO messages');
          } catch (e) {
            debugPrint('Migration v3->v4: $e');
          }
        }
        if (from <= 4) {
          await m.createTable(filterRules);
        }
        if (from <= 5) {
          await m.createTable(documentMetas);
        }
        if (from <= 6) {
          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN document_changes_json TEXT',
            );
          } catch (_) {}
        }
        if (from <= 7) {
          try {
            await customStatement(
              'ALTER TABLE document_metas ADD COLUMN display_name TEXT',
            );
          } catch (_) {}
        }
        if (from <= 8) {
          try {
            await customStatement(
              'ALTER TABLE projects ADD COLUMN scene_type TEXT NOT NULL DEFAULT \'casual\'',
            );
          } catch (_) {}
          try {
            await customStatement(
              'ALTER TABLE projects ADD COLUMN prompt_fields_json TEXT',
            );
          } catch (_) {}
        }
        if (from <= 9) {
          await m.createTable(memories);
        }
        if (from <= 10) {
          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN question_options_json TEXT',
            );
          } catch (_) {}
        }
        if (from <= 11) {
          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN thinking_steps_json TEXT',
            );
          } catch (_) {}
        }
        if (from <= 12) {
          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN is_incomplete INTEGER NOT NULL DEFAULT 0',
            );
          } catch (_) {}
        }
        if (from <= 13) {
          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN completion_tokens INTEGER NOT NULL DEFAULT 0',
            );
          } catch (_) {}
          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN prompt_tokens INTEGER NOT NULL DEFAULT 0',
            );
          } catch (_) {}
        }
        if (from <= 14) {
          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN cached_tokens INTEGER',
            );
          } catch (_) {}
        }
        if (from <= 15) {
          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN total_prompt_tokens INTEGER NOT NULL DEFAULT 0',
            );
          } catch (_) {}
        }
        if (from < 17) {
          await m.createTable(favorites);
          await customStatement(
            'INSERT INTO favorites (id, project_id, summary, content, source_message_id, created_at) '
            'SELECT id, project_id, content, content, source_id, created_at '
            'FROM memories WHERE source = \'user_favorite\'',
          );
        }
        if (from < 18) {
          await m.createTable(providerConfigs);
        }
        if (from < 19) {
          try {
            await customStatement(
              'ALTER TABLE messages ADD COLUMN media_json TEXT',
            );
          } catch (_) {}
        }
      },
    );
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'voicechat.db'));
    return NativeDatabase(file);
  });
}
