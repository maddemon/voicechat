# 聊天消息撤回与AI刷新功能 - 实现计划

## 功能概述

### 功能1：用户消息撤回

* 用户消息气泡增加「撤回」按钮

* 点击后弹出确认对话框，提示"撤回后后面的聊天记录全部都会清空"

* 确认后将消息内容填入输入框

* 清空该消息之后的所有聊天记录（含数据库）

* 文档状态回归到撤回前版本

### 功能2：AI回复刷新

* AI消息气泡现有的「朗读」「复制」「收藏」旁增加「刷新」按钮

* 让AI重新生成回复（相当于重新发送最后一条用户消息）

* **仅限于最后一条AI回复**

***

## 变更清单

### 1. MessageDao - 新增删除方法

**文件**: `lib/database/daos/message_dao.dart`

新增方法：

```dart
/// 删除指定时间之后的所有消息
Future<void> deleteAfterTimestamp(String chatId, DateTime timestamp) async {
  await (_db.delete(_db.messages)
    ..where((t) => t.chatId.equals(chatId))
    ..where((t) => t.timestamp.isBiggerThanValue(timestamp)))
    .go();
}

/// 删除单条消息
Future<void> deleteById(String messageId) async {
  await (_db.delete(_db.messages)..where((t) => t.id.equals(messageId))).go();
}
```

### 2. ChatCrudMixin - 新增删除与获取方法

**文件**: `lib/data/repositories/chat_repository/chat_crud.dart`

新增方法：

```dart
/// 删除指定消息之后的所有消息（数据库）
Future<void> deleteMessagesAfter(String chatId, DateTime after) async {
  await _messageDao.deleteAfterTimestamp(chatId, after);
}

/// 删除单条消息
Future<void> deleteMessage(String messageId) async {
  await _messageDao.deleteById(messageId);
}
```

### 3. ChatRepository - 暴露新方法

**文件**: `lib/data/repositories/chat_repository.dart`

新增方法：

```dart
Future<void> deleteMessagesAfter(String chatId, DateTime after) {
  return _crudMixin.deleteMessagesAfter(chatId, after);
}

Future<void> deleteMessage(String messageId) {
  return _crudMixin.deleteMessage(messageId);
}
```

### 4. DocumentService - 新增恢复快照方法

**文件**: `lib/services/document_service.dart`

新增方法：

```dart
/// 将文档恢复到指定时间戳的快照版本
Future<void> restoreDocumentSnapshot(
  String projectId,
  String docId,
  String snapshotTimestamp,
) async {
  final meta = await _metaDao.getById(docId);
  if (meta == null) throw Exception('文档不存在: $docId');
  final docDir = await _pathResolver.getProjectDocumentsDir(projectId);
  final file = File('${docDir.path}/${meta.filename}');
  final snapshotContent = await getSnapshot(projectId, docId, snapshotTimestamp);
  // 先保存当前版本为快照（防止误操作）
  if (await file.exists()) {
    await _saveSnapshot(projectId, meta.filename, await file.readAsString());
  }
  await file.writeAsString(snapshotContent);
  onDocumentChanged?.call();
}

/// 将文档恢复到指定时间点之前的最新快照
Future<void> rollbackDocument(
  String projectId,
  String docId,
  DateTime beforeTime,
) async {
  final snapshots = await listSnapshots(projectId, docId);
  // snapshots 是毫秒时间戳，已排序
  // 找到 beforeTime 之前最新的快照
  final beforeMs = beforeTime.millisecondsSinceEpoch.toString();
  String? targetSnapshot;
  for (final ts in snapshots) {
    if (int.parse(ts) <= int.parse(beforeMs)) {
      targetSnapshot = ts;
    } else {
      break;
    }
  }
  if (targetSnapshot != null) {
    await restoreDocumentSnapshot(projectId, docId, targetSnapshot);
  }
}
```

### 5. ChatMessagesMixin - 新增撤回与刷新方法

**文件**: `lib/providers/chat_provider/chat_messages_mixin.dart`

新增两个方法：

#### 5.1 撤回消息方法

```dart
/// 撤回指定索引的用户消息及其之后的所有消息
/// [messageIndex] 是要撤回的消息在 messages 列表中的索引
Future<void> recallMessage(int messageIndex) async {
  if (currentChat == null) return;
  if (messageIndex < 0 || messageIndex >= messages.length) return;
  
  final recalledMsg = messages[messageIndex];
  if (recalledMsg.role != MessageRole.user) return;
  
  final chatId = currentChat!.id;
  
  // 1. 收集被删除消息中涉及的文档变更
  final deletedMessages = messages.sublist(messageIndex);
  final affectedDocIds = <String>{};
  for (final msg in deletedMessages) {
    for (final change in msg.documentChanges) {
      affectedDocIds.add(change.documentId);
    }
  }
  
  // 2. 删除数据库中的消息（从 recalledMsg 开始的所有消息）
  await repository.deleteMessagesAfter(chatId, recalledMsg.timestamp);
  // 也删除 recalledMsg 本身（需要 >= 条件，deleteAfterTimestamp 是 >）
  await repository.deleteMessage(recalledMsg.id);
  
  // 3. 回滚受影响的文档
  final projectId = /* 需要传入 projectId */;
  for (final docId in affectedDocIds) {
    try {
      await documentService.rollbackDocument(projectId, docId, recalledMsg.timestamp);
    } catch (e) {
      debugPrint('文档回滚失败: $e');
    }
  }
  
  // 4. 更新内存中的消息列表
  messages = messages.sublist(0, messageIndex);
  
  // 5. 返回撤回的消息内容（用于填充输入框）
  notify();
  
  // 返回内容让调用方填入输入框
  return recalledMsgContent;
}
```

**关键设计决策**: 由于 `ChatMessagesMixin` 没有直接访问 `DocumentService` 和 `projectId`，需要重新考虑架构。

**修正方案**: 将撤回逻辑的核心部分放在 `ChatMessagesMixin` 中，但通过参数传入需要的依赖：

```dart
Future<String> recallMessage({
  required int messageIndex,
  required String projectId,
  required DocumentService documentService,
}) async {
  // ... 实现同上，使用参数传入的 projectId 和 documentService
}
```

或者在 `ChatProvider` 中直接实现（因为 `ChatProvider` 拥有 `_repository`），然后让 `chat_screen.dart` 通过 `ChatProvider` 调用。

**推荐方案**: 在 `ChatProvider` 中新增方法（因为 ChatProvider 可以访问所有需要的依赖），参数通过 `context` 获取。

不过查看代码，`ChatProvider` 目前不持有 `DocumentService`。回顾 `ChatRepository` 的构造函数，它接收 `DocumentService` 但不存储为字段。

**最终方案**:

* `DocumentService` 的恢复方法放在 DocumentService 中（已完成步骤4）

* 撤回消息的业务逻辑（删除消息 + 文档回滚协调）放在 `ChatProvider` 层或 `ChatMessagesMixin` 层

* 需要给 `ChatProvider` 增加持有 `DocumentService` 的能力，或者通过方法参数传入

查看 `ChatRepository` 构造：

```dart
ChatRepository({
  ...
  required DocumentService documentService,
  ...
})
```

`documentService` 传给了 `ConversationContextBuilder`，但 `ChatRepository` 本身不存储它。

**方案A**: 让 `ChatRepository` 存储 `DocumentService` 引用（最简单）
**方案B**: 在 `ChatMessagesMixin.recallMessage` 中通过参数传入

我选择 **方案A**，因为 DocumentService 与消息/DocumentChange 的协调是 Repository 层的职责。

#### 5.2 刷新 AI 回复方法

```dart
/// 重新生成最后一条AI回复
/// 前提：最后一条消息必须是 assistant 角色的消息
Future<void> regenerateLastResponse({
  required Project project,
  required String projectId,
  required DocumentService documentService,
  AppSettings? settings,
  String? focusDocument,
}) async {
  if (currentChat == null) return;
  if (messages.isEmpty) return;
  if (messages.last.role != MessageRole.assistant) return;
  
  // 找到最后一条用户消息（作为重新发送的 prompt）
  final lastUserIndex = messages.lastIndexWhere((m) => m.role == MessageRole.user);
  if (lastUserIndex < 0) return;
  
  final chatId = currentChat!.id;
  final lastAssistantMsg = messages.last;
  final lastUserMsg = messages[lastUserIndex];
  
  // 1. 删除最后一条 assistant 消息（数据库 + 内存）
  await repository.deleteMessage(lastAssistantMsg.id);
  messages.removeLast();
  
  // 2. 回滚最后一条 assistant 消息涉及的文档
  for (final change in lastAssistantMsg.documentChanges) {
    try {
      await documentService.rollbackDocument(
        projectId, change.documentId, lastAssistantMsg.timestamp);
    } catch (e) {
      debugPrint('文档回滚失败: $e');
    }
  }
  
  notify();
  
  // 3. 重新触发流式请求（复用现有 sendMessage 逻辑，但不保存用户消息）
  state = ChatState.streaming;
  currentStreamingContent = '';
  currentStreamingReasoning = '';
  lastGeneratedTitle = '';
  resetThinkTag();
  notify();
  
  // 构建历史（排除最后一条 assistant 消息，因为已经删了）
  final history = List<ChatMessage>.from(messages);
  
  final stream = repository.chatStreamWithTools(
    project: project,
    history: history,
    userMessage: lastUserMsg.content,
    chatSummary: currentChat?.summary,
    projectSummary: project.summary,
    deepThinkingEnabled: settings?.deepThinkingEnabled ?? false,
    defaultModel: settings?.model,
    focusDocument: focusDocument,
    contextInjectionEnabled: settings?.contextInjectionEnabled ?? true,
    currentChatId: currentChat?.id,
  );
  
  streamSubscription = stream.listen(
    // ... 同 sendMessage 的 listen 逻辑
  );
}
```

**优化建议**: 提取 `sendMessage` 中的流式监听逻辑为一个私有方法 `_listenToStream`，让 `sendMessage` 和 `regenerateLastResponse` 共用。

### 6. ChatRepository - 存储 DocumentService 引用

**文件**: `lib/data/repositories/chat_repository.dart`

修改构造函数，存储 `DocumentService`：

```dart
final DocumentService _documentService;

ChatRepository({
  ...
  required DocumentService documentService,
  ...
}) : _documentService = documentService, ... {
  ...
}
```

新增方法：

```dart
Future<void> rollbackDocument(String projectId, String docId, DateTime before) {
  return _documentService.rollbackDocument(projectId, docId, before);
}
```

### 7. ChatProvider - 新增公开方法

**文件**: `lib/providers/chat_provider.dart`

新增方法：

```dart
/// 撤回消息，返回被撤回的消息内容（用于填充输入框）
Future<String> recallMessage({
  required int messageIndex,
  required String projectId,
}) async {
  return (this as ChatMessagesMixin).recallMessage(
    messageIndex: messageIndex,
    projectId: projectId,
  );
}

/// 重新生成最后一条AI回复
Future<void> regenerateLastResponse({
  required Project project,
  AppSettings? settings,
  String? focusDocument,
}) async {
  return (this as ChatMessagesMixin).regenerateLastResponse(
    project: project,
    settings: settings,
    focusDocument: focusDocument,
  );
}
```

### 8. UI：用户消息气泡 - 增加撤回按钮

**文件**: `lib/screens/chat/chat_message_list.dart`

在 `_ChatMessageListState.buildMessageContent` 中，对于 `isSentByMe == true` 且 `!isStreaming` 的用户消息，在内容下方增加行动按钮行（类似 `_AssistantMessageActions`）。

**重要约束**：当 `ChatState == streaming`（AI正在思考或回复）时，撤回按钮必须禁用或隐藏，防止在流式响应过程中撤回导致状态混乱。

新建组件 `_UserMessageActions`：

```dart
class _UserMessageActions extends StatelessWidget {
  final int messageIndex;
  final VoidCallback onRecall;
  
  const _UserMessageActions({
    required this.messageIndex,
    required this.onRecall,
  });
  
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6.0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onRecall,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.undo, size: 14, color: ...),
                  const SizedBox(width: 2),
                  Text('撤回', style: TextStyle(fontSize: 11, color: ...)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
```

在 `textMessageBuilder` 的用户消息渲染部分，添加此组件。

### 9. UI：AI消息气泡 - 增加刷新按钮

**文件**: `lib/screens/chat/chat_message_list.dart`

在 `_AssistantMessageActions` 中，在「收藏」按钮之后添加「刷新」按钮。

需要传入两个参数：

* `bool isLastMessage`: 只有最后一条AI消息才显示

* `VoidCallback onRefresh`: 点击时触发的回调

判断逻辑：在 `textMessageBuilder` 中，判断当前消息是否是 `chatProvider.messages` 的最后一条，且 role 为 assistant。

### 10. UI：chat\_screen.dart - 处理撤回和刷新回调

**文件**: `lib/screens/chat_screen.dart`

#### 10.1 撤回回调

在 `ChatMessageList` 中传入 `onRecallMessage` 回调：

```dart
onRecallMessage: (int messageIndex, String messageContent) async {
  // 1. 弹出确认对话框
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('确认撤回'),
      content: const Text('撤回后后面的聊天记录全部都会清空，确定要撤回吗？'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确认撤回')),
      ],
    ),
  );
  
  if (confirmed != true || !mounted) return;
  
  // 2. 执行撤回
  final projectProvider = context.read<ProjectProvider>();
  final recalledContent = await chatProvider.recallMessage(
    messageIndex: messageIndex,
    projectId: projectProvider.currentProject.id,
  );
  
  // 3. 内容填入输入框
  textController.text = recalledContent;
  
  // 4. 刷新消息列表
  if (mounted) loadCurrentMessages();
}
```

#### 10.2 刷新回调

```dart
onRefreshLastResponse: () async {
  final chatProvider = context.read<ChatProvider>();
  final projectProvider = context.read<ProjectProvider>();
  final settingsProvider = context.read<SettingsProvider>();
  
  await chatProvider.regenerateLastResponse(
    project: projectProvider.currentProject,
    settings: settingsProvider.settings,
    focusDocument: chatProvider.focusDocument,
  );
}
```

### 11. UI：ChatMessageList - 新增回调参数

**文件**: `lib/screens/chat/chat_message_list.dart`

在 `ChatMessageList` 构造函数中新增：

```dart
final Future<void> Function(int messageIndex)? onRecallMessage;
final VoidCallback? onRefreshLastResponse;
```

***

## 实现顺序

1. **MessageDao** - 新增 `deleteAfterTimestamp` 和 `deleteById` 方法
2. **ChatCrudMixin** - 新增 `deleteMessagesAfter` 和 `deleteMessage` 方法
3. **DocumentService** - 新增 `rollbackDocument` 和 `restoreDocumentSnapshot` 方法
4. **ChatRepository** - 存储 `DocumentService` 引用，暴露新方法
5. **ChatMessagesMixin** - 新增 `recallMessage` 和 `regenerateLastResponse` 方法
6. **ChatProvider** - 新增公开方法
7. **UI 层** - `_AssistantMessageActions` 增加刷新按钮
8. **UI 层** - 用户消息增加撤回按钮（`_UserMessageActions`）
9. **UI 层** - `chat_screen.dart` 连接回调
10. **UI 层** - `ChatMessageList` 接收新回调参数

***

## 验证方式

1. 撤回功能：

   * 发送多条消息（含AI回复、文档修改）

   * 点击用户消息的撤回按钮 → 确认对话框出现

   * 确认后 → 消息列表被截断、输入框显示撤回消息内容

   * 数据库验证：多余消息已删除

   * 文档验证：修改的文档已回滚

2. 刷新功能：

   * 发送消息获取AI回复

   * 点击AI消息下的「刷新」按钮 → AI重新生成回复

   * 验证：只有最后一条AI回复有刷新按钮，历史AI消息没有

3. 流式回复中禁止撤回：

   * AI正在思考或流式回复时（`ChatState.streaming`），用户消息的「撤回」按钮应禁用或隐藏

   * 验证：发送消息后AI回复过程中，撤回按钮不可点击；回复完成后恢复可用

***

## 已识别问题清单

### 架构/分层问题

1. **MVVM 分层违反**：`ChatMessagesMixin` 直接调用 `DocumentService`（Service 层），违反 Provider→Repository→Service 约束。回滚协调应封装在 `ChatRepository` 中，Provider 只调 Repository。

2. **`regenerateLastResponse` 参数过多**：`project`, `documentService`, `settings`, `focusDocument` 等都通过方法参数传入，违反 GetIt DI 约定。这些依赖应通过构造注入持有。

### 数据一致性问题

3. **`deleteAfterTimestamp` 非原子操作**：撤回时先 `deleteAfterTimestamp`(>) 再 `deleteById`，两步之间若崩溃会导致数据不一致。应改为一次 `>= timestamp` 的删除。

4. **多文档回滚非事务性**：try-catch 吞掉异常，部分文档回滚成功、部分失败，导致文档状态不一致。应考虑全量回滚或失败后回滚已成功的部分。

5. **刷新删除后流式请求失败**：AI 消息已从数据库删除，若流式请求失败则消息丢失，无恢复机制。

### 代码/逻辑问题

6. **`recallMessage` 返回类型矛盾**：方法签名是 `Future<void>`，但第185行 `return recalledMsgContent` 返回 String。后续调用处用 `Future<String>`，类型不一致。

7. **缺少流式状态守卫**：`recallMessage` 和 `regenerateLastResponse` 未检查 `state != ChatState.streaming`，AI 回复进行中时触发会导致状态混乱。

8. **`projectId` 占位符未解决**：第169行 `final projectId = /* 需要传入 projectId */;` 仍是占位符。

9. **撤回后双重刷新**：`recallMessage` 内部已修改内存 `messages` 并 `notify()`，外部又调 `loadCurrentMessages()` 从数据库重载，可能导致闪烁或竞态。

### 实现顺序问题

10. **UI 步骤顺序错误**：步骤10（ChatMessageList 接收回调参数）应在步骤8、9（组件使用回调）之前，组件需先有参数定义。

### 边界/异常问题

11. **快照时间戳比较脆弱**：`rollbackDocument` 中用 `int.parse(ts) <= int.parse(beforeMs)` 比较字符串时间戳，若快照格式不一致会崩溃。

12. **刷新按钮边界**：若最后一条是用户消息（AI 尚未回复），无 AI 消息可刷新，计划未处理此场景。

