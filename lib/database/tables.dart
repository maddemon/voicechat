import 'package:drift/drift.dart';

import '../domain/models/scene_template.dart';

@DataClassName('ProjectRow')
class Projects extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get systemPrompt => text().named('system_prompt')();

  TextColumn get summary => text().named('summary').nullable()();

  TextColumn get model => text()();

  RealColumn get temperature => real()();

  TextColumn get documentsJson => text().named('documents_json').nullable()();

  TextColumn get sceneType => textEnum<SceneType>()
      .named('scene_type')
      .withDefault(const Constant('casual'))();

  TextColumn get promptFieldsJson =>
      text().named('prompt_fields_json').nullable()();

  DateTimeColumn get updatedAt => dateTime().named('updated_at')();

  DateTimeColumn get createdAt => dateTime().named('created_at')();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ChatRow')
class Chats extends Table {
  TextColumn get id => text()();

  TextColumn get projectId => text().named('project_id').nullable()();

  TextColumn get title => text()();

  TextColumn get summary => text().named('summary').nullable()();

  DateTimeColumn get createdAt => dateTime().named('created_at')();

  DateTimeColumn get updatedAt => dateTime().named('updated_at')();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MessageRow')
class Messages extends Table {
  TextColumn get id => text()();

  TextColumn get chatId => text().named('chat_id')();

  TextColumn get role => text()();

  TextColumn get content => text()();

  DateTimeColumn get timestamp => dateTime()();

  TextColumn get audioPath => text().named('audio_path').nullable()();

  TextColumn get documentChangesJson =>
      text().named('document_changes_json').nullable()();

  TextColumn get questionOptionsJson =>
      text().named('question_options_json').nullable()();

  TextColumn get thinkingStepsJson =>
      text().named('thinking_steps_json').nullable()();

  BoolColumn get isIncomplete =>
      boolean().named('is_incomplete').withDefault(const Constant(false))();

  IntColumn get completionTokens =>
      integer().named('completion_tokens').withDefault(const Constant(0))();

  IntColumn get promptTokens =>
      integer().named('prompt_tokens').withDefault(const Constant(0))();

  IntColumn get cachedTokens => integer().named('cached_tokens').nullable()();

  IntColumn get totalPromptTokens =>
      integer().named('total_prompt_tokens').withDefault(const Constant(0))();

  TextColumn get mediaJson => text().named('media_json').nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('FilterRuleRow')
class FilterRules extends Table {
  TextColumn get ruleId => text().named('rule_id')();

  TextColumn get pattern => text()();

  TextColumn get category => textEnum<FilterRuleCategory>()();

  BoolColumn get enabled => boolean().withDefault(const Constant(true))();

  DateTimeColumn get createdAt => dateTime().named('created_at')();

  DateTimeColumn get updatedAt => dateTime().named('updated_at')();

  @override
  Set<Column> get primaryKey => {ruleId};
}

@DataClassName('DocumentMetaRow')
class DocumentMetas extends Table {
  TextColumn get id => text()();

  TextColumn get projectId => text().named('project_id')();

  TextColumn get filename => text()();

  TextColumn get displayName => text().named('display_name').nullable()();

  TextColumn get summary => text().nullable()();

  DateTimeColumn get lastModified => dateTime().named('last_modified')();

  DateTimeColumn get createdAt => dateTime().named('created_at')();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MemoryRow')
class Memories extends Table {
  TextColumn get id => text()();

  TextColumn get projectId => text().named('project_id').nullable()();

  TextColumn get type => text()();

  TextColumn get content => text()();

  TextColumn get keywords => text().nullable()();

  TextColumn get source => text()();

  TextColumn get sourceId => text().named('source_id').nullable()();

  TextColumn get embeddingJson => text().named('embedding_json').nullable()();

  RealColumn get importance => real().withDefault(const Constant(0.5))();

  DateTimeColumn get createdAt => dateTime().named('created_at')();

  DateTimeColumn get lastAccessedAt => dateTime().named('last_accessed_at')();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('FavoriteRow')
class Favorites extends Table {
  TextColumn get id => text()();

  TextColumn get projectId => text().named('project_id').nullable()();

  TextColumn get summary => text()();

  TextColumn get content => text()();

  TextColumn get sourceMessageId =>
      text().named('source_message_id').nullable()();

  DateTimeColumn get createdAt => dateTime().named('created_at')();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ProviderConfigRow')
class ProviderConfigs extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get baseUrl => text().named('base_url')();

  TextColumn get apiKey => text().named('api_key')();

  TextColumn get modelIdsJson => text().named('model_ids_json')();

  DateTimeColumn get createdAt => dateTime().named('created_at')();

  @override
  Set<Column> get primaryKey => {id};
}

enum FilterRuleCategory {
  fillerWord,
  physiological,
  repetition,
}
