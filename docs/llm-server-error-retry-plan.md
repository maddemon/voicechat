# LLM 服务器连接失败 - 错误提示与重试功能

## 设计参考

参照 DeepSeek 网页版：
- 用户消息气泡**左侧**显示一个**黄色警告图标**，可点击重试
- 用户消息气泡**下方**显示一行灰色小字：**"服务器繁忙，请稍后重试"**
- 点击图标重新发送该消息

## 与 chat-recall-refresh-plan 的兼容性

`chat-recall-refresh-plan` 为用户消息气泡**内部**增加了「撤回」按钮（在消息内容下方）。本方案的重试图标在气泡**外部左侧**，两者不冲突：

```
  [⚠图标]  ┌──────────────────────┐
           │  用户消息内容          │
           │  [撤回] [复制]        │  ← 撤回按钮在气泡内部
           └──────────────────────┘
           服务器繁忙，请稍后重试          ← 本方案错误提示在气泡下方
```

当消息同时需要"撤回"和"重试"时：撤回操作清空该消息及后续记录；重试操作重新发送该消息。两者不会同时触发（重试状态仅在 LLM 返回 5xx 且消息未成功发送时出现）。

---

## 实施步骤

### Step 1: ChatMessage 模型增加 `errorMessage` 字段

**文件**: `lib/domain/models/message.dart`

在 `ChatMessage` 类中新增字段：
```dart
final String? errorMessage;
```

同步更新构造函数参数（默认 `null`）和 `copyWith()` 方法。

---

### Step 2: ChatProvider 增加重试状态

**文件**: `lib/providers/chat_provider.dart`

新增字段和 getter：
```dart
String? _retryMessageId;
String? get retryMessageId => _retryMessageId;
```

---

### Step 3: 修改 sendMessage 的 onError - 区分服务器错误

**文件**: `lib/providers/chat_provider/chat_messages_mixin.dart`

**当前逻辑**（约 L303-310）：
```dart
onError: (error, stackTrace) async {
  await finalizeStreaming(isIncomplete: true);
  if (currentChat?.id == chatId) {
    errorMessage = ErrorHandler.handleError(error, stackTrace);
    state = ChatState.error;
    notify();
  }
},
```

**新逻辑**：按错误类型分流：

#### 3.1 判断方法

```dart
bool _isServerError(Object error) {
  if (error is oai.ApiException) {
    return error.statusCode >= 500;
  }
  return false;
}
```

#### 3.2 服务器错误（5xx）分支

```dart
if (_isServerError(error)) {
  _abortStreamingWithoutSave();
  final idx = messages.indexWhere((m) => m.id == userMessage.id);
  if (idx >= 0) {
    messages[idx] = messages[idx].copyWith(
      errorMessage: '服务器繁忙，请稍后重试',
    );
  }
  _retryMessageId = userMessage.id;
  errorMessage = ErrorHandler.handleError(error, stackTrace);
  state = ChatState.error;
  notify();
}
```

- 不调 `finalizeStreaming`（不保存空 assistant 消息）
- 调 `_abortStreamingWithoutSave()` 清理流状态
- 给 userMessage 打上 `errorMessage` 标记

#### 3.3 非服务器错误（4xx 等）

保持现有行为：`finalizeStreaming(isIncomplete: true)` + error 状态。

#### 3.4 新增 `_abortStreamingWithoutSave()` 方法

```dart
void _abortStreamingWithoutSave() {
  _streamSubscription?.cancel();
  _typingTimer?.cancel();
  _clearStreamingFields();
  final chatId = activeStreamingChatId;
  if (chatId != null) {
    removeStreamingState(chatId);
  }
}
```

---

### Step 4: 新增 `retryMessage` 方法

**文件**: `lib/providers/chat_provider/chat_messages_mixin.dart`

```dart
Future<void> retryMessage({
  required Project project,
  required AppSettings? settings,
  String? focusDocument,
}) async {
  if (_retryMessageId == null || currentChat == null) return;

  final retryMsgId = _retryMessageId!;
  final msg = messages.firstWhere((m) => m.id == retryMsgId);
  final content = msg.content;

  _retryMessageId = null;
  final idx = messages.indexWhere((m) => m.id == retryMsgId);
  if (idx >= 0) {
    messages[idx] = messages[idx].copyWith(errorMessage: null);
  }
  errorMessage = '';
  state = ChatState.idle;
  notify();

  await sendMessage(
    project: project,
    content: content,
    deepThinkingEnabled: settings?.deepThinkingEnabled ?? false,
    settings: settings,
    focusDocument: focusDocument,
  );
}
```

---

### Step 5: ChatScreen 暴露重试回调

**文件**: `lib/screens/chat_screen.dart`

新增方法：
```dart
Future<void> _handleRetry() async {
  final chatProvider = context.read<ChatProvider>();
  final projectProvider = context.read<ProjectProvider>();
  final settingsProvider = context.read<SettingsProvider>();

  if (!_ensureApiKey()) return;

  await chatProvider.retryMessage(
    project: projectProvider.currentProject,
    settings: settingsProvider.settings,
    focusDocument: chatProvider.focusDocument,
  );
}
```

---

### Step 6: ChatMessageList UI - 重试图标 + 错误提示文字

**文件**: `lib/screens/chat/chat_message_list.dart`

#### 6.1 新增 `onRetry` 参数

```dart
final VoidCallback? onRetry;
```

#### 6.2 修改用户消息气泡渲染

在 `textMessageBuilder` 中（约 L266-282），对 `isSentByMe && domainMsg?.errorMessage != null` 的用户消息，包裹气泡：

```dart
// 在 return buildMessageContent(...) 的地方（约 L270），
// 对用户消息且有 errorMessage 的情况做包裹：

final messageWidget = buildMessageContent(
  context: context,
  theme: theme,
  isSentByMe: isSentByMe,
  reasoningText: domainMsg?.reasoningContent,
  displayText: message.text,
  isStreaming: false,
  messageId: message.id,
  documentChanges: domainMsg?.documentChanges ?? [],
  thinkingSteps: domainMsg?.thinkingSteps ?? [],
  isIncomplete: domainMsg?.isIncomplete ?? false,
  completionTokens: domainMsg?.completionTokens ?? 0,
);

if (isSentByMe && domainMsg?.errorMessage != null) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    mainAxisSize: MainAxisSize.max,
    children: [
      // 黄色重试图标
      InkWell(
        onTap: widget.onRetry,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.amber.shade100,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.amber.shade400),
          ),
          child: Icon(
            Icons.error_outline,
            size: 18,
            color: Colors.amber.shade700,
          ),
        ),
      ),
      const SizedBox(width: 8),
      // 气泡 + 错误提示
      Flexible(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            messageWidget,
            const SizedBox(height: 4),
            Text(
              domainMsg.errorMessage!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

return messageWidget;
```

**图标规格**：黄色圆形背景 + `Icons.error_outline` 图标 + 黄色边框

---

### Step 7: ChatScreen 传递 onRetry

**文件**: `lib/screens/chat_screen.dart`

在 `ChatMessageList` 构造处（约 L263）添加：
```dart
onRetry: _handleRetry,
```

---

## 修改文件清单

| 文件 | 修改内容 |
|------|---------|
| `lib/domain/models/message.dart` | 新增 `errorMessage` 字段 + `copyWith` |
| `lib/providers/chat_provider.dart` | 新增 `_retryMessageId` + getter |
| `lib/providers/chat_provider/chat_messages_mixin.dart` | 修改 `onError`、新增 `_isServerError`、`_abortStreamingWithoutSave`、`retryMessage` |
| `lib/screens/chat/chat_message_list.dart` | 新增 `onRetry` 参数、重试图标 + 错误文字 UI |
| `lib/screens/chat_screen.dart` | 新增 `_handleRetry`、传递 `onRetry` |

## 验证标准

1. LLM 返回 503 时：用户消息左侧出现黄色 `⚠` 图标，下方显示"服务器繁忙，请稍后重试"
2. 点击图标重新发送消息，成功后图标和文字消失
3. 非 5xx 错误保持原有 SnackBar 行为不变
4. 与撤回按钮不冲突：重试图标在气泡外部左侧，撤回按钮在气泡内部下方
5. `flutter analyze` 通过
6. `flutter test` 通过