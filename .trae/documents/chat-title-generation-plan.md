# 对话标题生成方案（修订版）

## 现状

[chat_messages_mixin.dart:L140-L154](file:///d:/Repos/LLM/lib/providers/chat_provider/chat_messages_mixin.dart#L140-L154)

当前在发送第一条消息时（`isFirstMessage`），用用户的纯文本内容调用 `repository.generateTitle()`，发起一次独立的同步 LLM 请求生成标题，fire-and-forget。

## 问题

1. **标题质量低**：仅凭用户第一条消息（可能就"你好"、"在吗"）生成标题，缺乏上下文
2. **性能浪费**：多一次独立 API 调用
3. **时机不对**：AI 还没回复就生成标题，对话方向未定

## 反馈整合

| 反馈 | 结论 |
|------|------|
| Tool call 不合适：平时聊天用不到这个 tool | ✅ 放弃 tool call 方案 |
| 豆包做法：第一次回复后才改标题 | ✅ 采用 "用户消息 + AI 回复" 作为上下文 |
| 手动编辑的标题不能被覆盖 | ✅ 仅当标题为默认值时才自动更新 |
| 后续提供手动编辑标题功能 | ✅ 保留扩展空间 |

## 方案：AI 第一次回复完成后生成标题

### 流程

```
用户发第一条消息 → AI 流式回复 → onDone 回调 → 
用【用户消息 + AI 回复完整内容】作为上下文，调用 generateTitle
→ 如果当前标题还是"新对话"，更新标题
```

### 改动点

#### 1. Provider：移动标题生成时机

在 [chat_messages_mixin.dart](file:///d:/Repos/LLM/lib/providers/chat_provider/chat_messages_mixin.dart) 中：

**删除** `sendMessage` 方法中的 `isFirstMessage` 标题生成逻辑（L140-L154）。

**在 `onDone` 回调中**新增判断：当 `isFirstMessage` 为 true 时，用 `用户消息 + AI回复内容` 作为上下文生成标题：

```dart
onDone: () async {
  // ... 现有的消息保存逻辑 ...
  
  if (isFirstMessage && currentStreamingContent.isNotEmpty) {
    final titleContext = '$userMessage\n$currentStreamingContent';
    unawaited(
      repository.generateTitle(titleContext).then((title) {
        if (title.isNotEmpty) {
          lastGeneratedTitle = title;
          repository.updateChatTitle(chatId, title);
          currentChat = currentChat!.copyWith(
            title: title,
            updatedAt: DateTime.now(),
          );
          notify();
        }
      }),
    );
  }

  unawaited(repository.updateChatSummary(chatId));
},
```

#### 2. Repository/ChatSummary：避免覆盖手动标题

当前 `generateTitle` 方法签名：

```dart
Future<String> generateTitle(String firstMessage) async {
```

改为更通用的：

```dart
Future<String> generateTitle(String context) async {
```

不影响调用方，只是参数名变化，更好地表达含义。

#### 3. 首次摘要时是否需要更新标题？

**不需要。** 理由：
- 标题在第一次 AI 回复后已经生成
- 后续对话演进，标题仍然概括对话主题，无需频繁更新
- 用户后续可手动编辑标题
- 如果在摘要时更新，需要额外判断"标题是否是用户手动编辑的"，增加复杂度

#### 4. 后续：手动编辑标题功能的扩展点

当实现手动编辑标题功能时，可以：
- 在 Chat model 中增加 `isTitleManuallyEdited` 字段（或类似标志）
- 自动更新标题时检查此字段，如果为 true 则跳过
- 用户手动编辑时将此字段设为 true

### 只需要改 1 个文件

| 文件 | 改动 |
|------|------|
| [chat_messages_mixin.dart](file:///d:/Repos/LLM/lib/providers/chat_provider/chat_messages_mixin.dart) | 删除 L140-L154，在 onDone 中新增标题生成逻辑 |
| [chat_summary.dart](file:///d:/Repos/LLM/lib/data/repositories/chat_repository/chat_summary.dart) | `generateTitle` 参数名从 `firstMessage` 改为 `context` |

### 不变动

- tool_definitions.dart ✅ 不动
- tool_executor.dart ✅ 不动
- chat_stream_mixin ✅ 不动
- ChatRepository API ✅ 不动（`generateTitle` 方法签名的参数名变化不影响外部调用）

### 优势

1. **标题质量高**：AI 回复 + 用户消息，完整上下文
2. **无额外 API 成本**：标题生成本身就是独立请求，但时机从消息发送提前到了 AI 回复后，上下文更丰富
3. **实现极简**：只改一个文件的核心逻辑
4. **可扩展**：未来手动编辑功能可以轻松接入
5. **不覆盖用户手动编辑**：仅当标题为默认值才自动更新