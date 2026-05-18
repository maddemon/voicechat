# 数据模型设计 — VoiceChat App

## 1. 数据库 Schema（drift ORM）

### 1.1 表定义

```dart
// lib/database/tables.dart

import 'package:drift/drift.dart';

// ============================================================
// Projects 表
// ============================================================
class Projects extends Table {
  TextColumn get id => text()();                          // UUID v4
  TextColumn get name => text()();                        // 项目名称
  TextColumn get systemPrompt => text().withDefault(const Constant(''))();  // 系统指令
  TextColumn get summary => text().nullable()();          // 项目全局摘要（跨 Chat 汇总）
  TextColumn get model => text().withDefault(const Constant('deepseek-chat'))();  // 模型名称
  RealColumn get temperature => real().withDefault(const Constant(0.7))();  // 温度参数
  TextColumn get documents => text().withDefault(const Constant('[]'))();   // 文档路径列表（JSON 数组）
  DateTimeColumn get createdAt => dateTime()();           // 创建时间
  DateTimeColumn get updatedAt => dateTime()();           // 更新时间

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================
// Messages 表
// ============================================================
class Messages extends Table {
  TextColumn get id => text()();                          // UUID v4
  TextColumn get projectId => text().references(Projects, #id, onDelete: KeyAction.cascade)();  // 关联 Project
  TextColumn get role => text().customConstraint('CHECK(role IN (\'user\', \'assistant\'))')();  // 角色
  TextColumn get content => text()();                     // 消息内容
  DateTimeColumn get timestamp => dateTime()();           // 时间戳
  TextColumn get audioPath => text().nullable()();        // 用户录音文件路径（可选）

  @override
  Set<Column> get primaryKey => {id};

  @override
  Set<Index> get indexes => {
    Index('idx_messages_project_time', 'projectId', 'timestamp'),
  };
}

// ============================================================
// Settings 表
// ============================================================
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
```

### 1.2 数据库初始化

```dart
// lib/database/database.dart

import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'tables.dart';

part 'database.g.dart';  // 由 build_runner 生成

@DriftDatabase(tables: [Projects, Messages, Settings])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // 后续版本升级逻辑
    },
  );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'voicechat.db'));
    return NativeDatabase(file);
  });
}
```

---

## 2. 数据模型分层

### 2.1 领域模型 (Domain Models)

位置：`lib/domain/models/` 或 `lib/data/models/`（简单项目可合并）

职责：干净的业务实体，不依赖任何外部框架。用于 Providers、Repositories 和 UI 层之间传递数据。

#### Project 模型

```dart
// lib/domain/models/project.dart

import 'package:uuid/uuid.dart';

class Project {
  final String id;
  final String name;
  final String systemPrompt;
  final String summary;
  final String model;
  final double temperature;
  final List<String> documents;
  final DateTime createdAt;
  final DateTime updatedAt;

  Project({
    String? id,
    required this.name,
    this.systemPrompt = '',
    this.summary = '',
    this.model = 'deepseek-chat',
    this.temperature = 0.7,
    this.documents = const [],
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  /// 从数据库行创建
  factory Project.fromRow(ProjectRow row) {
    return Project(
      id: row.id,
      name: row.name,
      systemPrompt: row.systemPrompt,
      summary: row.summary,
      model: row.model,
      temperature: row.temperature,
      documents: (row.documents as List).cast<String>(),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  /// 转为数据库兼容对象
  ProjectsCompanion toCompanion() {
    return ProjectsCompanion(
      id: Value(id),
      name: Value(name),
      systemPrompt: Value(systemPrompt),
      summary: Value(summary),
      model: Value(model),
      temperature: Value(temperature),
      documents: Value(documents),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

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

/// 创建 Project 的输入
class CreateProjectInput {
  final String name;
  final String? systemPrompt;
  final String? model;
  final double? temperature;
  final List<String>? documents;

  CreateProjectInput({
    required this.name,
    this.systemPrompt,
    this.model,
    this.temperature,
    this.documents,
  });
}
```

#### Message 模型

```dart
// lib/domain/models/message.dart

import 'package:uuid/uuid.dart';

enum MessageRole { user, assistant }

class ChatMessage {
  final String id;
  final String projectId;
  final MessageRole role;
  final String content;
  final DateTime timestamp;
  final String? audioPath;

  ChatMessage({
    String? id,
    required this.projectId,
    required this.role,
    required this.content,
    DateTime? timestamp,
    this.audioPath,
  })  : id = id ?? const Uuid().v4(),
        timestamp = timestamp ?? DateTime.now();

  /// 从数据库行创建
  factory ChatMessage.fromRow(MessageRow row) {
    return ChatMessage(
      id: row.id,
      projectId: row.projectId,
      role: row.role == 'user' ? MessageRole.user : MessageRole.assistant,
      content: row.content,
      timestamp: row.timestamp,
      audioPath: row.audioPath,
    );
  }

  /// 转为数据库兼容对象
  MessagesCompanion toCompanion() {
    return MessagesCompanion(
      id: Value(id),
      projectId: Value(projectId),
      role: Value(role == MessageRole.user ? 'user' : 'assistant'),
      content: Value(content),
      timestamp: Value(timestamp),
      audioPath: Value(audioPath),
    );
  }

  /// 构建 LLM API 请求的消息格式
  Map<String, String> toLLMMessage() {
    return {
      'role': role == MessageRole.user ? 'user' : 'assistant',
      'content': content,
    };
  }
}

/// 构建 LLM 上下文消息列表
/// 组装 5 层上下文：
///   1. systemPrompt（写作风格/规则）
///   2. projectSummary（跨 Chat 全局摘要）
///   3. chatSummary（当前 Chat 增量摘要）
///   4. 参考文档（按需注入）
///   5. 最近历史消息 + 当前提问
List<Map<String, String>> buildContextMessages({
  required String systemPrompt,
  required List<ChatMessage> history,
  required String currentUserMessage,
  int maxHistoryLength = 20,
  String? chatSummary,       // 当前会话摘要（方案C 增量摘要）
  String? projectSummary,    // 项目全局摘要
  List<String>? documents,   // 参考文档
}) {
  final messages = <Map<String, String>>[];

  // 1. System Prompt
  if (systemPrompt.isNotEmpty) {
    messages.add({'role': 'system', 'content': systemPrompt});
  }

  // 2. 项目全局摘要
  if (projectSummary != null && projectSummary.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【项目进展】$projectSummary'});
  }

  // 3. 当前会话摘要
  if (chatSummary != null && chatSummary.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【本次对话背景】$chatSummary'});
  }

  // 4. 参考文档
  if (documents != null && documents.isNotEmpty) {
    for (final doc in documents) {
      messages.add({'role': 'system', 'content': '【参考文档】$doc'});
    }
  }

  // 5. 历史消息（最近 20 条，节省 Token）
  final recentHistory = history.length > maxHistoryLength
      ? history.sublist(history.length - maxHistoryLength)
      : history;
  for (final msg in recentHistory) {
    messages.add(msg.toLLMMessage());
  }

  // 6. 当前用户消息
  messages.add({'role': 'user', 'content': currentUserMessage});

  return messages;
}
```

#### 设置模型

```dart
// lib/domain/models/settings.dart

class AppSettings {
  final String deepseekApiKey;
  final String model;
  final bool ttsEnabled;
  final double ttsSpeed;
  final int maxHistoryLength;
  final InteractionMode interactionMode;
  final int vadSensitivity;     // VAD 灵敏度 0-3
  final int vadSilenceTimeout;  // VAD 静默超时（ms）

  AppSettings({
    this.deepseekApiKey = '',
    this.model = 'deepseek-chat',
    this.ttsEnabled = true,
    this.ttsSpeed = 0.5,
    this.maxHistoryLength = 20,
    this.interactionMode = InteractionMode.button,
    this.vadSensitivity = 2,
    this.vadSilenceTimeout = 1500,
  });

  AppSettings copyWith({
    String? deepseekApiKey,
    String? model,
    bool? ttsEnabled,
    double? ttsSpeed,
    int? maxHistoryLength,
    InteractionMode? interactionMode,
    int? vadSensitivity,
    int? vadSilenceTimeout,
  }) {
    return AppSettings(
      deepseekApiKey: deepseekApiKey ?? this.deepseekApiKey,
      model: model ?? this.model,
      ttsEnabled: ttsEnabled ?? this.ttsEnabled,
      ttsSpeed: ttsSpeed ?? this.ttsSpeed,
      maxHistoryLength: maxHistoryLength ?? this.maxHistoryLength,
      interactionMode: interactionMode ?? this.interactionMode,
      vadSensitivity: vadSensitivity ?? this.vadSensitivity,
      vadSilenceTimeout: vadSilenceTimeout ?? this.vadSilenceTimeout,
    );
  }

  Map<String, String> toMap() {
    return {
      'deepseekApiKey': deepseekApiKey,
      'model': model,
      'ttsEnabled': ttsEnabled.toString(),
      'ttsSpeed': ttsSpeed.toString(),
      'maxHistoryLength': maxHistoryLength.toString(),
      'interactionMode': interactionMode.name,
      'vadSensitivity': vadSensitivity.toString(),
      'vadSilenceTimeout': vadSilenceTimeout.toString(),
    };
  }

  factory AppSettings.fromMap(Map<String, String> map) {
    return AppSettings(
      deepseekApiKey: map['deepseekApiKey'] ?? '',
      model: map['model'] ?? 'deepseek-chat',
      ttsEnabled: map['ttsEnabled'] == 'true',
      ttsSpeed: double.tryParse(map['ttsSpeed'] ?? '') ?? 0.5,
      maxHistoryLength: int.tryParse(map['maxHistoryLength'] ?? '') ?? 20,
      interactionMode: InteractionMode.values.firstWhere(
        (e) => e.name == map['interactionMode'],
        orElse: () => InteractionMode.button,
      ),
      vadSensitivity: int.tryParse(map['vadSensitivity'] ?? '') ?? 2,
      vadSilenceTimeout: int.tryParse(map['vadSilenceTimeout'] ?? '') ?? 1500,
    );
  }
}

enum InteractionMode {
  button,   // 按键触发
  vad,      // VAD 免按键
  smart,    // 智能混合
}
```

---

### 2.2 API 原始模型 (Data Models)

位置：`lib/data/models/`

职责：映射外部 API 的原始响应结构。仅用于 Services 和 Repositories 之间，不直接暴露给 UI。

#### DeepSeek Chat 响应模型

```dart
// lib/data/models/deepseek_response.dart

class DeepSeekChatResponse {
  final String id;
  final String model;
  final List<Choice> choices;

  DeepSeekChatResponse({
    required this.id,
    required this.model,
    required this.choices,
  });

  factory DeepSeekChatResponse.fromJson(Map<String, dynamic> json) {
    return DeepSeekChatResponse(
      id: json['id'] as String,
      model: json['model'] as String,
      choices: (json['choices'] as List)
          .map((e) => Choice.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class Choice {
  final int index;
  final MessageDelta delta;
  final String? finishReason;

  Choice({
    required this.index,
    required this.delta,
    this.finishReason,
  });

  factory Choice.fromJson(Map<String, dynamic> json) {
    return Choice(
      index: json['index'] as int,
      delta: MessageDelta.fromJson(json['delta'] as Map<String, dynamic>),
      finishReason: json['finish_reason'] as String?,
    );
  }
}

class MessageDelta {
  final String? role;
  final String? content;

  MessageDelta({this.role, this.content});

  factory MessageDelta.fromJson(Map<String, dynamic> json) {
    return MessageDelta(
      role: json['role'] as String?,
      content: json['content'] as String?,
    );
  }
}
```

#### 讯飞 ASR 响应模型

```dart
// lib/data/models/xunfei_asr_response.dart

class XunfeiAsrResponse {
  final int code;
  final String message;
  final String? data;

  XunfeiAsrResponse({
    required this.code,
    required this.message,
    this.data,
  });

  factory XunfeiAsrResponse.fromJson(Map<String, dynamic> json) {
    return XunfeiAsrResponse(
      code: json['code'] as int,
      message: json['message'] as String,
      data: json['data'] as String?,
    );
  }

  bool get isSuccess => code == 0;
}
```

---

## 3. DAO 层设计（数据库访问）

### 3.1 ProjectDao

```dart
// lib/database/daos/project_dao.dart

import 'package:drift/drift.dart';
import '../database.dart';
import '../tables.dart';
import '../../models/project.dart';

part 'project_dao.g.dart';  // 由 build_runner 生成

@DriftAccessor(tables: [Projects])
class ProjectDao extends DatabaseAccessor<AppDatabase> with _$ProjectDaoMixin {
  ProjectDao(super.db);

  /// 创建 Project
  Future<Project> create(CreateProjectInput input) async {
    final project = Project(
      name: input.name,
      systemPrompt: input.systemPrompt ?? '',
      model: input.model ?? 'deepseek-chat',
      temperature: input.temperature ?? 0.7,
    );
    await into(projects).insert(project.toCompanion());
    return project;
  }

  /// 获取所有 Project（按更新时间倒序）
  Future<List<Project>> getAll() async {
    final rows = await (select(projects)
        .orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
        .get());
    return rows.map((row) => Project.fromRow(row)).toList();
  }

  /// 根据 ID 获取 Project
  Future<Project?> getById(String id) async {
    final row = await (select(projects)..where((t) => t.id.equals(id))).getSingleOrNull();
    return row != null ? Project.fromRow(row) : null;
  }

  /// 更新 Project
  Future<void> update(String id, {
    String? name,
    String? systemPrompt,
    String? model,
    double? temperature,
    List<String>? documents,
  }) async {
    final now = DateTime.now();
    await (update(projects)..where((t) => t.id.equals(id))).write(
      ProjectsCompanion(
        name: name != null ? Value(name) : const Value.absent(),
        systemPrompt: systemPrompt != null ? Value(systemPrompt) : const Value.absent(),
        model: model != null ? Value(model) : const Value.absent(),
        temperature: temperature != null ? Value(temperature) : const Value.absent(),
        documents: documents != null ? Value(documents) : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
  }

  /// 删除 Project（级联删除关联消息）
  Future<void> delete(String id) async {
    await (delete(projects)..where((t) => t.id.equals(id))).go();
  }
}
```

### 3.2 MessageDao

```dart
// lib/database/daos/message_dao.dart

import 'package:drift/drift.dart';
import '../database.dart';
import '../tables.dart';
import '../../models/message.dart';

part 'message_dao.g.dart';  // 由 build_runner 生成

@DriftAccessor(tables: [Messages])
class MessageDao extends DatabaseAccessor<AppDatabase> with _$MessageDaoMixin {
  MessageDao(super.db);

  /// 插入消息
  Future<ChatMessage> insert(ChatMessage message) async {
    await into(messages).insert(message.toCompanion());
    return message;
  }

  /// 按 Project 分页查询（按时间正序）
  Future<List<ChatMessage>> getByProjectId(
    String projectId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final rows = await (select(messages)
        ..where((t) => t.projectId.equals(projectId))
        ..orderBy([(t) => OrderingTerm.asc(t.timestamp)])
        ..limit(limit, offset: offset)
    ).get();
    return rows.map((row) => ChatMessage.fromRow(row)).toList();
  }

  /// 获取最近 N 条消息（按时间倒序）
  Future<List<ChatMessage>> getLastN(String projectId, int n) async {
    final rows = await (select(messages)
        ..where((t) => t.projectId.equals(projectId))
        ..orderBy([(t) => OrderingTerm.desc(t.timestamp)])
        ..limit(n)
    ).get();
    return rows.reversed.map((row) => ChatMessage.fromRow(row)).toList();
  }

  /// 删除 Project 下所有消息
  Future<void> deleteByProjectId(String projectId) async {
    await (delete(messages)..where((t) => t.projectId.equals(projectId))).go();
  }
}
```

---

## 4. Repository 层设计（数据转换与聚合）

### 4.1 ChatRepository

```dart
// lib/data/repositories/chat_repository.dart

import '../../domain/models/message.dart';
import '../../domain/models/project.dart';
import '../../database/daos/message_dao.dart';
import '../models/deepseek_response.dart';
import '../services/llm_service.dart';

class ChatRepository {
  final LlmService _llmService;
  final MessageDao _messageDao;

  ChatRepository({
    required LlmService llmService,
    required MessageDao messageDao,
  })  : _llmService = llmService,
        _messageDao = messageDao;

  /// 构建 LLM 请求上下文
  List<Map<String, String>> buildContext({
    required Project project,
    required List<ChatMessage> history,
    required String currentUserMessage,
  }) {
    final messages = <Map<String, String>>[];

    if (project.systemPrompt.isNotEmpty) {
      messages.add({'role': 'system', 'content': project.systemPrompt});
    }

    final recentHistory = history.length > project.maxHistoryLength
        ? history.sublist(history.length - project.maxHistoryLength)
        : history;
    for (final msg in recentHistory) {
      messages.add(msg.toLLMMessage());
    }

    messages.add({'role': 'user', 'content': currentUserMessage});
    return messages;
  }

  /// 流式对话：转换 Service 原始数据为领域模型
  Stream<String> chatStream({
    required Project project,
    required List<ChatMessage> history,
    required String userMessage,
  }) {
    final context = buildContext(
      project: project,
      history: history,
      currentUserMessage: userMessage,
    );

    return _llmService.chatStream(
      messages: context,
      model: project.model,
      temperature: project.temperature,
    );
  }

  /// 保存用户消息
  Future<ChatMessage> saveUserMessage({
    required String projectId,
    required String content,
    String? audioPath,
  }) async {
    final message = ChatMessage(
      projectId: projectId,
      role: MessageRole.user,
      content: content,
      audioPath: audioPath,
    );
    return await _messageDao.insert(message);
  }

  /// 保存 AI 消息
  Future<ChatMessage> saveAssistantMessage({
    required String projectId,
    required String content,
  }) async {
    final message = ChatMessage(
      projectId: projectId,
      role: MessageRole.assistant,
      content: content,
    );
    return await _messageDao.insert(message);
  }

  /// 获取历史消息
  Future<List<ChatMessage>> getHistory(String projectId, {int limit = 50}) {
    return _messageDao.getByProjectId(projectId, limit: limit);
  }
}
```

### 4.2 ProjectRepository

```dart
// lib/data/repositories/project_repository.dart

import '../../domain/models/project.dart';
import '../../database/daos/project_dao.dart';

class ProjectRepository {
  final ProjectDao _projectDao;

  ProjectRepository({required ProjectDao projectDao})
      : _projectDao = projectDao;

  Future<Project> create(CreateProjectInput input) => _projectDao.create(input);
  Future<List<Project>> getAll() => _projectDao.getAll();
  Future<Project?> getById(String id) => _projectDao.getById(id);
  Future<void> update(String id, {String? name, String? systemPrompt, List<String>? documents}) =>
      _projectDao.update(id, name: name, systemPrompt: systemPrompt, documents: documents);
  Future<void> delete(String id) => _projectDao.delete(id);
}
```

---

## 5. Service 层（外部 API 封装）

### 5.1 LLM Service

```dart
// lib/services/llm_service.dart

import 'dart:convert';
import 'package:dio/dio.dart';

class LlmService {
  final Dio _dio;
  final String _apiKey;
  final String _baseUrl = 'https://api.deepseek.com/v1';

  LlmService({required String apiKey, Dio? dio})
      : _apiKey = apiKey,
        _dio = dio ?? Dio(BaseOptions(
          baseUrl: _baseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 30),
        ));

  /// 流式对话，返回 token 流
  Stream<String> chatStream({
    required List<Map<String, String>> messages,
    String model = 'deepseek-chat',
    double temperature = 0.7,
  }) async* {
    final response = await _dio.post(
      '/chat/completions',
      options: Options(
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        responseType: ResponseType.stream,
      ),
      data: {
        'model': model,
        'messages': messages,
        'stream': true,
        'temperature': temperature,
      },
    );

    final stream = response.data.stream as Stream<List<int>>;
    final decoder = const Utf8Decoder();
    String buffer = '';

    await for (final chunk in stream) {
      buffer += decoder.convert(chunk);
      final lines = buffer.split('\n');
      buffer = lines.removeLast();  // 保留未完成的行

      for (final line in lines) {
        if (!line.startsWith('data: ')) continue;

        final data = line.substring(6).trim();
        if (data == '[DONE]') return;

        try {
          final json = jsonDecode(data) as Map<String, dynamic>;
          final delta = json['choices']?[0]?['delta'] as Map<String, dynamic>?;
          final content = delta?['content'] as String?;
          if (content != null && content.isNotEmpty) {
            yield content;
          }
        } catch (_) {
          // 忽略解析错误
        }
      }
    }
  }

  /// 非流式对话（备用）
  Future<String> chatSync({
    required List<Map<String, String>> messages,
    String model = 'deepseek-chat',
    double temperature = 0.7,
  }) async {
    final response = await _dio.post(
      '/chat/completions',
      options: Options(headers: {
        'Authorization': 'Bearer $_apiKey',
        'Content-Type': 'application/json',
      }),
      data: {
        'model': model,
        'messages': messages,
        'stream': false,
        'temperature': temperature,
      },
    );

    return response.data['choices']?[0]?['message']?['content'] ?? '';
  }
}
```

### 5.2 ASR Service

```dart
// lib/services/asr_service.dart

import 'dart:convert';
import 'dart:io';
import 'dart:crypto';
import 'package:dio/dio.dart';

class AsrService {
  final Dio _dio;
  final String _appId;
  final String _apiKey;
  final String _apiSecret;
  final String _baseUrl = 'https://api.xfyun.cn/v1/service/v1/iat';

  AsrService({
    required String appId,
    required String apiKey,
    required String apiSecret,
    Dio? dio,
  })  : _appId = appId,
        _apiKey = apiKey,
        _apiSecret = apiSecret,
        _dio = dio ?? Dio();

  /// 一句话识别：上传音频文件，返回识别文字
  Future<String> recognize(String audioFilePath) async {
    final audioFile = File(audioFilePath);
    if (!await audioFile.exists()) {
      throw Exception('音频文件不存在: $audioFilePath');
    }

    // 1. 读取音频文件为 base64
    final audioBytes = await audioFile.readAsBytes();
    final audioBase64 = base64Encode(audioBytes);

    // 2. 计算签名
    final curTime = (DateTime.now().millisecondsSinceEpoch / 1000).round().toString();
    final param = jsonEncode({
      'engine_type': 'sms16k',
      'aue': 'wav',
    });
    final paramBase64 = base64Encode(utf8Encode(param));
    final signStr = '$_apiKey$curTime$paramBase64';
    final digest = Hmac(sha256, utf8Encode(_apiSecret)).convert(utf8Encode(signStr));
    final sign = base64Encode(digest.bytes);

    // 3. 发送请求
    final response = await _dio.post(
      _baseUrl,
      options: Options(headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
      }),
      data: {
        'app_id': _appId,
        'audio': audioBase64,
        'param': paramBase64,
        'signature': sign,
        'ts': curTime,
      },
    );

    // 4. 解析结果
    final data = response.data as Map<String, dynamic>;
    if (data['code'] == 0) {
      return data['data'] as String? ?? '';
    } else {
      throw Exception('ASR 识别失败: ${data['message']} (code: ${data['code']})');
    }
  }
}
```

---

## 6. 数据流示例

### 6.1 发送一条语音消息的完整数据流

```
1. 用户按下蓝牙耳机键
   → VoiceChatMediaSession.onMediaButtonEvent(ACTION_DOWN)
   → EventChannel: 'onButtonDown'
   → RecordingProvider.startRecording()

2. 用户松开按键
   → VoiceChatMediaSession.onMediaButtonEvent(ACTION_UP)
   → EventChannel: 'onButtonUp'
   → RecordingProvider.stopRecording()
   → 录音文件保存到 /cache/recording_xxx.wav

3. ASR 识别（Service 层）
   → AsrService.recognize('/cache/recording_xxx.wav')
   → 返回原始 XunfeiAsrResponse

4. Repository 层处理
   → ChatRepository.saveUserMessage(content: "今天天气怎么样？")
   → MessageDao.insert(...)  // 保存到数据库
   → ChatRepository.buildContext(
       project: currentProject,
       history: recentHistory,
       currentUserMessage: "今天天气怎么样？",
     )
   → 输出干净的消息列表

5. LLM 调用（Service 层）
   → LlmService.chatStream(messages: contextMessages)
   → Stream<String> 逐 token 输出

6. 流式接收 AI 回复
   → ChatProvider 逐 token 更新 UI
   → onDone: ChatRepository.saveAssistantMessage(content: fullResponse)

7. TTS 朗读
   → TtsService.speak(aiResponse)
```

### 6.2 VAD 免按键数据流

```
1. 用户自然说话
   → WebRTC VAD (FFI) 持续检测音频流
   → 检测到人声开始（VAD 返回 1）

2. 启动录音（含 200ms 预缓冲）
   → RecordingProvider.startRecording()
   → 通知 UI：显示"聆听中..."

3. 用户停止说话
   → VAD 检测到静默超过 1500ms
   → RecordingProvider.stopRecording()

4. 后续流程同按键模式（ASR → LLM → TTS）
```
