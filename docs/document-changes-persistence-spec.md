# DocumentChanges 持久化方案

## 背景

侧边栏改造方案（`sidebar-redesign-plan.md`）步骤5要求：在聊天气泡中展示文档变更摘要卡片。但当前 `ChatMessage.documentChanges` 字段仅在 domain 模型中存在，从未被赋值，也未持久化到数据库。消息重载后变更记录丢失。

本方案解决：在 `update_document` 工具执行时捕获 diff 结果，随 assistant 消息一起持久化。

---

## 核心设计

**AI 仍然是全量写入文档**，diff 只是事后对比，用于向用户展示"改了什么"。AI 的可靠性不受影响。

数据流：

```
ToolExecutor._updateDocument()
  ├─ 调用 DocumentService.updateDocument() 得到 DiffResult
  ├─ 把 DiffResult 封装进 ToolExecutionResult.documentChange
  │
ChatStreamMixin.chatStreamWithTools()
  ├─ 从 ToolExecutionResult 提取 DocumentChange
  ├─ 通过 ChatToolCallCompletedEvent 传递到 Provider 层
  │
ChatStreamingMixin (Provider)
  ├─ 收到事件后，收集所有 DocumentChange
  │
ChatMessagesMixin.sendMessage() onDone
  ├─ 把收集的 DocumentChanges 传给 saveAssistantMessage()
  │
ChatCrudMixin.saveAssistantMessage()
  ├─ 构造带 documentChanges 的 ChatMessage
  │
MessageDao.insert()
  ├─ 持久化到数据库 (新增 document_changes_json 列)
  │
MessageDao._toDomain()
  └─ 还原 documentChanges
```

---

## 改动清单

### 1. ToolExecutionResult 增加 documentChange 字段

**文件**: `lib/services/tool_executor.dart`

```dart
class ToolExecutionResult {
  final String toolCallId;
  final String toolName;
  final String result;
  final bool success;
  final DocumentChange? documentChange;  // 新增

  const ToolExecutionResult({
    required this.toolCallId,
    required this.toolName,
    required this.result,
    required this.success,
    this.documentChange,
  });
}
```

### 2. ToolExecutor._updateDocument() 捕获 DiffResult

**文件**: `lib/services/tool_executor.dart`

将 `_updateDocument` 改为返回 `ToolExecutionResult`，内部从 `DiffResult` 构造 `DocumentChange`：

```dart
Future<ToolExecutionResult> _updateDocument(
  Project project,
  CompletedToolCall toolCall,
  Map<String, dynamic> args,
) async {
  final filename = args['filename'] as String;
  final content = args['content'] as String;
  final diffResult =
      await _documentService.updateDocument(project.id, filename, content);

  final documentChange = DocumentChange(
    filename: filename,
    added: diffResult.added,
    removed: diffResult.removed,
    diffSummary: diffResult.summary,
  );

  return ToolExecutionResult(
    toolCallId: toolCall.id,
    toolName: toolCall.name,
    result: '文档 $filename 已更新。${diffResult.summary}',
    success: true,
    documentChange: documentChange,
  );
}
```

### 3. ToolExecutor.execute() 特殊处理 update_document

**文件**: `lib/services/tool_executor.dart`

```dart
@override
Future<List<ToolExecutionResult>> execute(
  Project project,
  List<CompletedToolCall> toolCalls,
) async {
  final results = <ToolExecutionResult>[];
  for (final tc in toolCalls) {
    try {
      final args = jsonDecode(tc.arguments) as Map<String, dynamic>;
      if (tc.name == 'update_document') {
        final result = await _updateDocument(project, tc, args);
        results.add(result);
      } else {
        final result = await _executeSingle(project, tc.name, args);
        results.add(ToolExecutionResult(
          toolCallId: tc.id,
          toolName: tc.name,
          result: result,
          success: true,
        ));
      }
    } catch (e) {
      results.add(ToolExecutionResult(
        toolCallId: tc.id,
        toolName: tc.name,
        result: '执行失败: $e',
        success: false,
      ));
    }
  }
  return results;
}
```

### 4. ChatToolCallCompletedEvent 增加 documentChange

**文件**: `lib/data/repositories/chat_repository/chat_stream.dart`

```dart
class ChatToolCallCompletedEvent extends ChatStreamEvent {
  final String toolCallId;
  final String summary;
  final String? detail;
  final DocumentChange? documentChange;

  ChatToolCallCompletedEvent(
    this.toolCallId,
    this.summary, {
    this.detail,
    this.documentChange,
  });
}
```

### 5. ChatStreamMixin.chatStreamWithTools() 传递 documentChange

**文件**: `lib/data/repositories/chat_repository/chat_stream.dart`

```dart
for (final r in results) {
  yield ChatToolCallCompletedEvent(
    r.toolCallId,
    r.toSummary(Duration.zero),
    detail: r.result,
    documentChange: r.documentChange,
  );
}
```

### 6. ChatStreamingMixin 增加 documentChanges 收集器

**文件**: `lib/providers/chat_provider/chat_streaming_mixin.dart`

新增字段：

```dart
List<DocumentChange> _documentChanges = [];
List<DocumentChange> get documentChanges => _documentChanges;

void clearDocumentChanges() {
  _documentChanges = [];
}
```

修改 `onToolCallCompleted`：

```dart
void onToolCallCompleted(String toolCallId, String summary,
    {String? detail, DocumentChange? documentChange}) {
  _toolCallStatuses = _toolCallStatuses
      .map((s) => s.toolCallId == toolCallId
          ? s.copyWith(
              phase: ToolCallPhase.done,
              summary: summary,
              detail: detail,
              elapsed: DateTime.now().difference(s.startTime),
            )
          : s)
      .toList();
  if (documentChange != null) {
    _documentChanges.add(documentChange);
  }
  notify();
}
```

### 7. ChatMessagesMixin 传递 documentChanges

**文件**: `lib/providers/chat_provider/chat_messages_mixin.dart`

事件处理传递 `documentChange`：

```dart
case ChatToolCallCompletedEvent(
    :final toolCallId,
    :final summary,
    :final detail,
    :final documentChange,
  ):
  onToolCallCompleted(toolCallId, summary,
      detail: detail, documentChange: documentChange);
```

`onDone` 中收集并传递：

```dart
onDone: () async {
  // ... 现有代码 ...
  if (currentStreamingContent.isNotEmpty ||
      currentStreamingReasoning.isNotEmpty) {
    final fullContent = // ... 现有 ...

    final docChanges = List<DocumentChange>.from(documentChanges);
    clearDocumentChanges();

    final assistantMessage = await repository.saveAssistantMessage(
      chatId: chatId,
      content: fullContent,
      documentChanges: docChanges,
    );
    // ... 后续现有代码 ...
  }
}
```

### 8. ChatRepository.saveAssistantMessage() 加 documentChanges 参数

**文件**: `lib/data/repositories/chat_repository.dart`

```dart
Future<ChatMessage> saveAssistantMessage({
  required String chatId,
  required String content,
  List<DocumentChange> documentChanges = const [],
}) async {
  return await _crudMixin.saveAssistantMessage(
    chatId: chatId,
    content: content,
    documentChanges: documentChanges,
  );
}
```

### 9. ChatCrudMixin.saveAssistantMessage() 加 documentChanges

**文件**: `lib/data/repositories/chat_repository/chat_crud.dart`

```dart
Future<ChatMessage> saveAssistantMessage({
  required String chatId,
  required String content,
  List<DocumentChange> documentChanges = const [],
}) async {
  final message = ChatMessage(
    chatId: chatId,
    role: MessageRole.assistant,
    content: content,
    documentChanges: documentChanges,
  );
  return await _messageDao.insert(message);
}
```

### 10. 数据库表新增 document_changes_json 列

**文件**: `lib/database/tables.dart`

```dart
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

  @override
  Set<Column> get primaryKey => {id};
}
```

### 11. MessageDao 处理 documentChangesJson

**文件**: `lib/database/daos/message_dao.dart`

`insert()` 中持久化：

```dart
Future<ChatMessage> insert(ChatMessage message) async {
  final row = MessageRow(
    id: message.id,
    chatId: message.chatId,
    role: message.role == MessageRole.user ? 'user' : 'assistant',
    content: message.content,
    timestamp: message.timestamp,
    audioPath: message.audioPath,
    documentChangesJson: message.documentChanges.isNotEmpty
        ? jsonEncode(message.documentChanges.map((c) => c.toJson()).toList())
        : null,
  );

  await _db.into(_db.messages).insert(
        MessagesCompanion.insert(
          id: row.id,
          chatId: row.chatId,
          role: row.role,
          content: row.content,
          timestamp: row.timestamp,
          audioPath: row.audioPath != null
              ? Value(row.audioPath)
              : const Value.absent(),
          documentChangesJson: row.documentChangesJson != null
              ? Value(row.documentChangesJson!)
              : const Value.absent(),
        ),
      );

  return message;
}
```

`_toDomain()` 中还原：

```dart
ChatMessage _toDomain(MessageRow row) {
  final reasoning = _extractReasoning(row.content);
  final content = _extractContent(row.content);

  List<DocumentChange> docChanges = [];
  if (row.documentChangesJson != null &&
      row.documentChangesJson!.isNotEmpty) {
    try {
      final list = jsonDecode(row.documentChangesJson!) as List<dynamic>;
      docChanges = list
          .map((e) => DocumentChange.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {}
  }

  return ChatMessage(
    id: row.id,
    chatId: row.chatId,
    role: row.role == 'user' ? MessageRole.user : MessageRole.assistant,
    content: content,
    timestamp: row.timestamp,
    audioPath: row.audioPath,
    reasoningContent: reasoning.isNotEmpty ? reasoning : null,
    documentChanges: docChanges,
  );
}
```

### 12. 数据库 Migration

**文件**: `lib/database/database.dart`

```dart
@override
int get schemaVersion => 7;

@override
MigrationStrategy get migration {
  return MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // ... 现有 migrations ...
      if (from <= 6) {
        try {
          await customStatement(
            'ALTER TABLE messages ADD COLUMN document_changes_json TEXT',
          );
        } catch (_) {}
      }
    },
  );
}
```

---

## 文件变更汇总

| 文件 | 操作 | 说明 |
|------|------|------|
| `lib/services/tool_executor.dart` | 修改 | ToolExecutionResult 加 documentChange；_updateDocument 返回 ToolExecutionResult；execute 特殊处理 update_document |
| `lib/data/repositories/chat_repository/chat_stream.dart` | 修改 | ChatToolCallCompletedEvent 加 documentChange；chatStreamWithTools 传递 |
| `lib/providers/chat_provider/chat_streaming_mixin.dart` | 修改 | 增加 _documentChanges 收集器；修改 onToolCallCompleted |
| `lib/providers/chat_provider/chat_messages_mixin.dart` | 修改 | onDone 收集并传递 documentChanges；事件处理传递 documentChange |
| `lib/data/repositories/chat_repository.dart` | 修改 | saveAssistantMessage 加 documentChanges 参数 |
| `lib/data/repositories/chat_repository/chat_crud.dart` | 修改 | saveAssistantMessage 加 documentChanges 参数 |
| `lib/database/tables.dart` | 修改 | Messages 表加 document_changes_json 列 |
| `lib/database/daos/message_dao.dart` | 修改 | insert 和 _toDomain 处理 documentChangesJson |
| `lib/database/database.dart` | 修改 | schemaVersion 7 + migration |

---

## 与 sidebar-redesign-plan.md 的关系

本方案是 `sidebar-redesign-plan.md` 步骤5（聊天气泡中文档变更展示）的前置依赖。步骤5的 UI 展示部分（在 `chat_message_list.dart` 中展示文档变更卡片）只有在本文档的持久化方案完成后，才能在消息重载后正确显示文档变更。

**实施顺序建议**：
1. 先实施本文档的持久化方案（数据层）
2. 再实施 sidebar-redesign-plan.md 步骤5的 UI 展示
