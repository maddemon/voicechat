import 'dart:io';

import 'package:uuid/uuid.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(tables: [Projects, Messages, Chats])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  void dispose() {
    close();
  }

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
      },
      onUpgrade: (m, from, to) async {
        if (from == 1) {
          await m.createTable(chats);

          await customStatement(
            'ALTER TABLE messages ADD COLUMN chat_id TEXT NOT NULL DEFAULT \'\'',
          );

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
          await customStatement(
            'ALTER TABLE chats ADD COLUMN summary TEXT DEFAULT \'\'',
          );
          await customStatement(
            'ALTER TABLE projects ADD COLUMN summary TEXT DEFAULT \'\'',
          );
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