# 上下文用量进度 + 上下文压缩优化 — 详细设计文档

## 1. 背景与目标

### 1.1 现状

- 聊天气泡底部有三个操作按钮：**朗读**、**复制**、**收藏**，每个按钮均为「图标 + 文字」形式
- 项目中已有 `ModelRegistry` 配置各模型的 `maxContextTokens`（上下文窗口大小），也有 `ContextBudget` 做预算分配和截断
- 但 **LLM API 流式响应中的 usage 信息（prompt_tokens/completion_tokens/total_tokens/cached_tokens）从未被读取**，`ChatProvider` 无任何 token 用量字段，UI 也无法感知上下文消耗
- 上下文压缩依赖粗略估算（`text.length / 1.5`、`history.length * 50`），历史截断按消息条数而非 token 数，实际误差很大；DeepSeek V4 的 context caching 能力完全未被利用（`ModelInfo.supportsCache` 写了但没用）

### 1.2 目标

1. **新增上下文进度指示器**：在 AppBar actions 区域新增环形进度指示器（原停止按钮位置），展示当前会话占用上下文窗口的百分比（会话级，不属于某条消息）
2. **移除停止按钮**：AppBar 中的停止生成按钮移除；用户发送新消息即可中断当前回复，或切走对话/关闭 App
3. **蓝牙图标按需显示**：蓝牙图标改为仅当蓝牙设备已连接或语音模式激活时才显示，默认隐藏
4. **按钮去文字**：朗读/复制/收藏按钮只保留图标，去掉文字标签
5. **TTS 播报状态色**：朗读按钮在播报时为蓝色（`colorScheme.primary`），未播报时为默认灰色
6. **单条消息 token 消耗**：助手气泡底部展示本次回复消耗的 `completionTokens`（如 `1.2K tokens`），需持久化到数据库
7. **数据来源**：从 LLM API 流式响应的 `usage` 字段读取真实 token 用量
8. **用真实 token 数据替代瞎猜估算**：将 API 返回的 `promptTokens` 反馈给 `ContextBudget`，逐步校准估算参数，替换粗糙的 `estimateTokens()` 和按条数的历史截断
9. **提高 DeepSeek 缓存命中率**：利用 `cachedTokens` 数据监控缓存命中情况，调整注入内容的前缀排列策略

---

## 2. 技术调研

### 2.1 openai_dart 5.0.0 包的 Usage API

已验证源码，确认可用：

```dart
// ChatStreamAccumulator 在流结束后可用
accumulator.usage  // → Usage?

// Usage 类结构
class Usage {
  final int promptTokens;       // 输入 token 数（必填）
  final int? completionTokens;  // 输出 token 数（可空）
  final int totalTokens;        // 总 token 数（必填）
  final PromptTokensDetails? promptTokensDetails;  // 含 cachedTokens
  final CompletionTokensDetails? completionTokensDetails;
}

// promptTokensDetails
class PromptTokensDetails {
  final int? cachedTokens;  // 缓存命中的 token 数
}
```

`ChatStreamAccumulator.add(event)` 内部已实现：`if (event.usage != null) _usage = event.usage;`，即流式事件中最后一个包含 usage 的 chunk 会自动保存。

### 2.2 streamOptions 支持确认 ⭐ 已验证

`openai_dart` 5.0.0 **已原生支持** `StreamOptions`，`ChatCompletionCreateRequest` 有 `streamOptions` 字段，无需升级包：

```dart
final request = oai.ChatCompletionCreateRequest(
  model: model,
  messages: messages,
  streamOptions: oai.StreamOptions(includeUsage: true),  // ✅ 可用
);
```

测试文件 `completions_test.dart:204-244` 中有完整测试用例，CHANGELOG 记录在 #405 合入。**DeepSeek API 要求流式请求中携带 `"stream_options": {"include_usage": true}` 才会在最后一个 chunk 返回 usage。**

### 2.3 DeepSeek V4 的 Context Caching

DeepSeek V4 支持前缀缓存：若连续请求的**消息前缀**（从第一条 system 消息开始的连续相同前缀）完全一致，命中缓存的 token 不收费。关键约束：

- 只能缓存一段连续前缀
- 前缀任意位置变更（包括截断长度变化、内容顺序变化）→ 缓存全量 miss
- 缓存命中 token 数通过 `usage.promptTokensDetails.cachedTokens` 获取

当前代码的问题：

- 注入内容（documentIndex / memoryContext / otherChatSummaries）被 `ContextBudget.allocate()` 动态截断
- 每次截断边界不同 → 前缀不一致 → 缓存命中率为 0

### 2.4 多轮 tool call 的 usage 累积

`chatStreamWithTools()` 最多执行 5 轮 tool call 循环，每轮都会产生一次 API 调用和对应的 usage。对于上下文进度和预算：

- **prompt_tokens 取最后一轮的值**：最后一轮的 prompt_tokens 代表当前上下文的总消耗（包含之前所有历史+注入内容+本轮输入+工具结果）
- **不累加 prompt_tokens**：每轮的 prompt_tokens 已包含之前所有内容
- **cachedTokens 取第一轮的值**：只有第一轮 API 调用的前缀可能命中缓存（因为后续轮次添加了 tool results，前缀已变）

---

## 3. 改造范围总览

| 序号 | 文件                                                                      | 改造内容                                                                              |
| ---- | ------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| 1    | `lib/services/llm_client.dart`                                            | 新增 `UsageEvent` + `streamOptions` + 异常路径中读取 usage + 流结束后 yield usage     |
| 2    | `lib/data/repositories/chat_repository/chat_stream.dart`                  | 新增 `ChatUsageEvent`，传递 usage 到上层；授权 `streamOptions` 参数                   |
| 3    | `lib/utils/context_budget.dart`                                           | 修复同名类冲突；新增基于真实 usage 的反推校准方法；缓存友好前缀排序                   |
| 4    | `lib/data/repositories/chat_repository/conversation_context_builder.dart` | 使用统一的 `ContextInjectionResult`，传递 `maxHistoryTokens` 到下游                   |
| 5    | `lib/domain/models/message.dart`                                          | `_truncateHistory` 改为 token 驱动截断 + `buildApiContextMessages` 固定注入前缀顺序   |
| 6    | `lib/providers/chat_provider/chat_streaming_mixin.dart`                   | 新增 `_contextTokens`/`_maxContextTokens` 字段及 `onUsageReceived()`；snapshot 持久化 |
| 7    | `lib/providers/chat_provider/chat_messages_mixin.dart`                    | 监听 `ChatUsageEvent`，调用 `onUsageReceived()`；设置 maxContextTokens                |
| 8    | `lib/providers/chat_provider.dart`                                        | 暴露 `contextTokens`/`maxContextTokens`/`contextUsageRatio` getter                    |
| 9    | `lib/domain/models/chat_streaming_state.dart`                             | 新增 `contextTokens` 字段                                                             |
| 10   | `lib/screens/chat/chat_app_bar.dart`                                      | AppBar 改造：移除停止按钮、actions 新增环形进度+蓝牙按需显示、点击弹出详情             |
| 11   | `lib/screens/chat/chat_message_list.dart`                                 | 按钮 UI 改造：去文字、TTS 蓝色、气泡底部新增 completionTokens 文字                   |
| 12   | `lib/database/`                                                           | `messages` 表新增 `completion_tokens` / `prompt_tokens` 字段，持久化 usage            |

---

## 4. 详细设计

### 4.1 数据层：LlmClient 读取 usage + 启用 streamOptions

**文件**：`lib/services/llm_client.dart`

#### 4.1.1 新增 UsageEvent

```dart
class UsageEvent extends StreamEvent {
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final int? cachedTokens;
  UsageEvent({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    this.cachedTokens,
  });
}
```

#### 4.1.2 chatStream() 方法修改

在请求中添加 `streamOptions`，在流结束后读取 usage：

```dart
Stream<StreamEvent> chatStream({...}) async* {
  final request = oai.ChatCompletionCreateRequest(
    model: model,
    messages: messages,
    tools: hasTools ? tools : null,
    temperature: deepThinkingEnabled ? null : temperature,
    reasoningEffort: deepThinkingEnabled ? oai.ReasoningEffort.high : null,
    streamOptions: oai.StreamOptions(includeUsage: true),  // ← 新增
  );

  oai.ChatStreamAccumulator accumulator;
  try {
    final stream = _client.chat.completions.createStream(request);
    accumulator = oai.ChatStreamAccumulator();
    var prevReasoningLen = 0;

    await for (final event in stream) {
      accumulator.add(event);

      final choices = event.choices;
      final textDelta = (choices != null && choices.isNotEmpty)
          ? choices.first.delta.content
          : null;
      if (textDelta != null && textDelta.isNotEmpty) {
        yield TextTokenEvent(textDelta, isReasoning: false);
      }

      final currentReasoning = accumulator.reasoningContent;
      if (currentReasoning.length > prevReasoningLen) {
        final delta = currentReasoning.substring(prevReasoningLen);
        prevReasoningLen = currentReasoning.length;
        yield TextTokenEvent(delta, isReasoning: true);
      }
    }
  } on oai.ApiException catch (e, stackTrace) {
    final event = _buildUsageEvent(accumulator.usage);
    if (event != null) yield event;
    ErrorHandler.handleError(e, stackTrace);
    rethrow;
  } catch (e, stackTrace) {
    final event = _buildUsageEvent(accumulator.usage);
    if (event != null) yield event;
    ErrorHandler.handleError(e, stackTrace);
    rethrow;
  }

  // 流正常结束后读取 usage
  final event = _buildUsageEvent(accumulator.usage);
  if (event != null) yield event;

  if (accumulator.hasToolCalls) {
    yield ToolCallsEvent(
      accumulator.toolCalls
          .map((tc) => CompletedToolCall(
                id: tc.id,
                name: tc.function.name,
                arguments: tc.function.arguments,
              ))
          .toList(),
      reasoningContent: accumulator.reasoningContent.isNotEmpty
          ? accumulator.reasoningContent
          : null,
      textContent: accumulator.toChatCompletion().text,
    );
  }
}

/// 从 Usage 构造 UsageEvent，无数据时返回 null。
/// 返回 null 而非 UsageEvent 是为了让调用方可以 if (event != null) yield event;
UsageEvent? _buildUsageEvent(oai.Usage? usage) {
  if (usage == null) return null;
  return UsageEvent(
    promptTokens: usage.promptTokens,
    completionTokens: usage.completionTokens ?? 0,
    totalTokens: usage.totalTokens,
    cachedTokens: usage.promptTokensDetails?.cachedTokens,
  );
}
```

**关键决策**：`UsageEvent` 在 `ToolCallsEvent` 之前 yield，确保上层先收到 usage（用于校准 ContextBudget），再处理 tool call 循环。

**关于辅助方法**：`_buildUsageEvent()` 返回 `UsageEvent?`（不含 `yield`），由 `async*` 函数中 `if (event != null) yield event;` 调用。这避免了在普通方法中使用 `yield` 的编译错误，同时消除了三段重复代码。

### 4.2 数据层：ChatStream 传递 usage

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`

**关于 `chatStream()`（无工具版本）**：`ChatStreamMixin.chatStream()` 返回 `Stream<String>`，不是 `Stream<ChatStreamEvent>`，调用方是标题生成和摘要生成等辅助场景，不经过 `sendMessage()` → `ChatProvider` 链路。该路径**不需要转发 UsageEvent**。新增 `UsageEvent` 类型时，`chatStream()` 中的 `if (event is TextTokenEvent)` 保持不变，`UsageEvent` 自动落入隐式 else 被忽略，不会造成编译 break。如需显式确认，可加一个空 case：

```dart
// chat_stream.dart:130-143
await for (final event in _llmClient!.chatStream(...)) {
  switch (event) {
    case TextTokenEvent(:final token, :final isReasoning):
      // 现有逻辑
      yield ...;
    case UsageEvent _:  // ← 显式忽略，防止 lint 告警
      break;
  }
}
```

#### 4.2.1 新增 ChatUsageEvent

```dart
class ChatUsageEvent extends ChatStreamEvent {
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final int? cachedTokens;
  ChatUsageEvent({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    this.cachedTokens,
  });
}
```

#### 4.2.2 chatStreamWithTools() 方法修改

在每轮的 `_llmClient!.chatStream()` 流循环中，新增 `UsageEvent` 分支：

```dart
await for (final event in _llmClient!.chatStream(...)) {
  switch (event) {
    case TextTokenEvent(:final token, :final isReasoning):
      yield ChatTextEvent(token, isReasoning: isReasoning);
    case UsageEvent(:final promptTokens, :final completionTokens,
        :final totalTokens, :final cachedTokens):
      yield ChatUsageEvent(
        promptTokens: promptTokens,
        completionTokens: completionTokens,
        totalTokens: totalTokens,
        cachedTokens: cachedTokens,
      );
    case ToolCallsEvent(...):
      // 现有逻辑不变
  }
}
```

**多轮 tool call 下的 usage 策略**：每轮 API 调用结束后都 yield `ChatUsageEvent`，上层 `ChatProvider` 每次收到时直接用最新值覆盖 `_contextTokens`。最后一轮的 `promptTokens` 就是当前上下文的总消耗（含所有工具结果）。

`cachedTokens` 只在第一轮有意义，后续轮次因前缀变了缓存必然 miss。

### 4.3 上下文预算层：用真实 token 数据替代瞎猜

**涉及文件**：

- `lib/utils/context_budget.dart`
- `lib/data/repositories/chat_repository/conversation_context_builder.dart`
- `lib/domain/models/message.dart`

#### 4.3.1 问题：当前估算极其粗糙

```dart
// context_budget.dart:35 — 纯字符数 ÷ 1.5
int estimateTokens(String text) => (text.length / 1.5).ceil();

// conversation_context_builder.dart:94 — 每条消息猜 50 token
historyTokens: history.length * 50,

// message.dart:173-180 — 按条数截断，不关心 token
_truncateHistory(history, maxHistoryLength=20);
```

#### 4.3.2 改进：分阶段校准

**Phase 1（本次）**——将 `maxHistoryTokens` 传递到 `_truncateHistory`，改为 token 驱动截断：

```dart
// message.dart — 替换 _truncateHistory
List<ChatMessage> _truncateHistoryByTokens(
  List<ChatMessage> history,
  int maxTokens, {
  int tokensPerMessage = 50,  // 初始估算，后续会用真实数据校准
}) {
  if (history.isEmpty) return history;
  // 从最新消息开始往前累加
  var used = 0;
  final kept = <ChatMessage>[];
  for (var i = history.length - 1; i >= 0; i--) {
    final est = _estimateMessageTokens(history[i], tokensPerMessage);
    if (used + est > maxTokens && kept.isNotEmpty) break;
    kept.insert(0, history[i]);
    used += est;
  }
  return kept;
}

int _estimateMessageTokens(ChatMessage msg, int fallback) {
  if (msg.content.isEmpty) return fallback;
  // 中文约 1 字符 ≈ 0.6~1.0 token，低于下限时用 fallback，不设上限
  final est = (msg.content.length * 0.6).ceil();
  return est < (fallback ~/ 2) ? fallback ~/ 2 : est;
}
```

**Phase 2（后续）**——用真实 usage 反推校准参数：

在 `ChatProvider.onUsageReceived()` 中，利用 API 返回的 `promptTokens`，减去已知的注入 token 估算，反推出历史消息的实际 token 消耗，记录在 `_tokenEstimator` 中供下一轮使用。

#### 4.3.3 提高缓存命中率：固定前缀排序

当前 `_buildContextEntries()` 中系统消息的拼接顺序不稳定（注入内容被动态截断后会改变整体长度前缀）。

**改进**：固定注入内容的拼接顺序，将最稳定的内容放在最前面：

```dart
// conversation_context_builder.dart — _buildContextEntries 的固定拼接顺序
List<_SystemEntry> _buildContextEntries({...}) {
  final entries = <_SystemEntry>[];
  // 1. systemPrompt —— 永远不变，最适合做缓存前缀
  if (systemPrompt.isNotEmpty) entries.add(_SystemEntry(systemPrompt));
  // 2. 文档列表（名称稳定，不常变）
  if (documents != null && documents.isNotEmpty) { ... }
  // 3. projectSummary —— 较少变动
  if (projectSummary != null && projectSummary.isNotEmpty) { ... }
  // 4. chatSummary —— 本次对话固定
  if (chatSummary != null && chatSummary.isNotEmpty) { ... }
  // 5. focusDocument —— 可能变化
  if (focusDocument != null && focusDocument.isNotEmpty) { ... }
  // 6. documentIndex —— 可能被截断（变动源）
  if (documentIndex != null && documentIndex.isNotEmpty) { ... }
  // 7. memoryContext —— 可能被截断（变动源）
  if (memoryContext != null && memoryContext.isNotEmpty) { ... }
  // 8. otherChatSummaries —— 可能被截断（变动源）
  if (otherChatSummaries != null && otherChatSummaries.isNotEmpty) { ... }
  // 9. searchEnabled 提示 —— 稳定
  if (searchEnabled) { ... }
  return entries;
}
```

这样即使 #6~#8 被截断，前面的稳定前缀仍可命中缓存。

#### 4.3.4 修复同名类 `ContextInjectionResult`

当前存在两个同名类：

| 文件                                | 字段                                                                                       |
| ----------------------------------- | ------------------------------------------------------------------------------------------ |
| `context_budget.dart`               | `documentIndex, memoryContext, otherChatSummaries, maxHistoryTokens, truncated`            |
| `conversation_context_builder.dart` | `documentIndex, memoryContext, otherChatSummaries`（缺 `maxHistoryTokens` 和 `truncated`） |

**修复**：删除 `conversation_context_builder.dart` 中的同名类，统一使用 `context_budget.dart` 中的 `ContextInjectionResult`，这样 `ContextBudget.allocate()` 返回的 `maxHistoryTokens` 和 `truncated` 就能一路传到 `buildApiContextMessages()`。

```dart
// conversation_context_builder.dart
import '../../../utils/context_budget.dart';  // ← 使用统一的 ContextInjectionResult

class ConversationContextBuilder {
  // 删除本地的 ContextInjectionResult 类定义
  ...
  Future<ContextInjectionResult> buildContextInjections({...}) async {
    // 返回类型改为 context_budget.dart 的 ContextInjectionResult
    ...
  }
}
```

`buildContextInjections()` 的返回值新增 `maxHistoryTokens`，调用方 `chatStreamWithTools()` 将其传递给 `buildApiContextMessages()`。

### 4.4 状态层：ChatStreamingMixin 存储用量

**文件**：`lib/providers/chat_provider/chat_streaming_mixin.dart`

#### 4.4.1 新增字段

```dart
int _contextTokens = 0;
int _completionTokens = 0;  // 最近一次请求的输出 token 数
int _maxContextTokens = 0;
int? _cachedTokens;  // 最近一次请求的缓存命中数
```

#### 4.4.2 新增方法

```dart
void onUsageReceived(int promptTokens, int completionTokens,
    int totalTokens, {int? cachedTokens}) {
  _contextTokens = promptTokens;
  _completionTokens = completionTokens;  // ← 新增
  _cachedTokens = cachedTokens;
  if (!_isBackgroundStreaming) {
    _saveStreamingSnapshot();
    notify();
  }
}

void setMaxContextTokens(int maxTokens) {
  // ⭐ 中途切换模型时记录旧值，如果 maxContextTokens 突变则重新粗估
  final oldMax = _maxContextTokens;
  _maxContextTokens = maxTokens;
  if (oldMax > 0 && oldMax != maxTokens) {
    // 模型窗口变了但 contextTokens 不变，用旧比例映射到新窗口
    // 例如旧模型 128K 时 60K（46.9%），切到 32K 后估算为 ~15K
    final oldRatio = _contextTokens / oldMax;
    _contextTokens = (_maxContextTokens * oldRatio * 0.5).toInt();
    _completionTokens = 0;
    _cachedTokens = null;
  }
}
```

#### 4.4.3 重置与持久化逻辑

```dart
// ── 清空：同时重置 contextTokens / completionTokens ──
void _clearStreamingFields() {
  currentStreamingContent = '';
  currentStreamingReasoning = '';
  // ... 原有字段清空 ...
  _contextTokens = 0;        // ← 新增
  _completionTokens = 0;     // ← 新增
  _cachedTokens = null;      // ← 新增
  // ...
}

// ── 后台冻结：不清除 contextTokens，后台流继续累积 ──
void freezeWithoutNotify() {
  if (_activeStreamingChatId == null) return;
  _isBackgroundStreaming = true;
  _typingTimer?.cancel();
  _flushBuffersToSnapshot();  // 含 _contextTokens 写入 snapshot
  // ... 原有 UI 字段清空 ...
  // _contextTokens 保留不重置 ← 关键
}

// ── 切回对话：从 snapshot 恢复 ──
void restoreStreamingState(String chatId) {
  _isBackgroundStreaming = false;
  final saved = _streamingStates[chatId];
  if (saved == null) {
    currentStreamingContent = '';
    currentStreamingReasoning = '';
    // ...
    _contextTokens = 0;       // ← 新增：无 snapshot 则归零
    _completionTokens = 0;    // ← 新增
    _cachedTokens = null;     // ← 新增
    _activeStreamingChatId = null;
    return;
  }
  currentStreamingContent = saved.streamingContent;
  currentStreamingReasoning = saved.streamingReasoning;
  // ...
  _contextTokens = saved.contextTokens;        // ← 新增：从 snapshot 恢复
  _completionTokens = saved.completionTokens;  // ← 新增：从 snapshot 恢复
  _cachedTokens = null;                        // ← 新增（cachedTokens 跨 session 无意义）
  _activeStreamingChatId = chatId;
  // ...
  notify();
}

// ── snapshot 写入 ──
void _saveStreamingSnapshot() {
  final chatId = _activeStreamingChatId;
  if (chatId == null) return;

  if (_isBackgroundStreaming) {
    final existing = _streamingStates[chatId];
    if (existing != null) {
      _streamingStates[chatId] = existing.copyWith(
        thinkingSteps: List.from(_thinkingSteps),
        toolCallStatuses: List.from(_toolCallStatuses),
        documentChanges: List.from(_documentChanges),
        isReasoningActive: _isReasoningActive,
        isInThinkTag: _isInThinkTag,
        contextTokens: _contextTokens,        // ← 新增
        completionTokens: _completionTokens,  // ← 新增
      );
    }
    return;
  }

  _streamingStates[chatId] = ChatStreamingState(
    chatId: chatId,
    streamingContent: currentStreamingContent,
    streamingReasoning: currentStreamingReasoning,
    accumulatedContent: _accumulatedContent,
    thinkingSteps: List.from(_thinkingSteps),
    toolCallStatuses: List.from(_toolCallStatuses),
    documentChanges: List.from(_documentChanges),
    isReasoningActive: _isReasoningActive,
    isInThinkTag: _isInThinkTag,
    contextTokens: _contextTokens,        // ← 新增
    completionTokens: _completionTokens,  // ← 新增
  );
}
```

#### 4.4.4 ChatStreamingState 扩展

**文件**：`lib/domain/models/chat_streaming_state.dart`

```dart
final int contextTokens;
final int completionTokens;

const ChatStreamingState({
  required this.chatId,
  this.streamingContent = '',
  this.streamingReasoning = '',
  this.accumulatedContent = '',
  this.thinkingSteps = const [],
  this.toolCallStatuses = const [],
  this.documentChanges = const [],
  this.isReasoningActive = false,
  this.isInThinkTag = false,
  this.contextTokens = 0,          // ← 新增，默认 0
  this.completionTokens = 0,        // ← 新增，默认 0
});

ChatStreamingState copyWith({
  String? streamingContent,
  String? streamingReasoning,
  String? accumulatedContent,
  List<ThinkingStep>? thinkingSteps,
  List<ToolCallStatus>? toolCallStatuses,
  List<DocumentChange>? documentChanges,
  bool? isReasoningActive,
  bool? isInThinkTag,
  int? contextTokens,              // ← 新增
  int? completionTokens,           // ← 新增
}) {
  return ChatStreamingState(
    chatId: chatId,
    streamingContent: streamingContent ?? this.streamingContent,
    streamingReasoning: streamingReasoning ?? this.streamingReasoning,
    accumulatedContent: accumulatedContent ?? this.accumulatedContent,
    thinkingSteps: thinkingSteps ?? this.thinkingSteps,
    toolCallStatuses: toolCallStatuses ?? this.toolCallStatuses,
    documentChanges: documentChanges ?? this.documentChanges,
    isReasoningActive: isReasoningActive ?? this.isReasoningActive,
    isInThinkTag: isInThinkTag ?? this.isInThinkTag,
    contextTokens: contextTokens ?? this.contextTokens,  // ← 新增
    completionTokens: completionTokens ?? this.completionTokens,  // ← 新增
  );
}
```

#### 4.4.5 历史对话加载后的粗估初始进度

当用户打开一个已有 N 轮对话的历史会话时，因为没有发送新消息所以未收到 usage，`_contextTokens` 为 0。在 `loadMessages()` 后用小成本的粗估给用户一个初始参考值：

```dart
// chat_provider.dart
Future<void> loadMessages() async {
  if (currentChat == null) return;
  state = ChatState.loading;
  notify();

  try {
    messages = await repository.getHistory(currentChat!.id);
    state = ChatState.idle;

    // ⭐ 历史对话初始进度：优先从 DB 读取精确值
    final model = currentChat?.model ?? 'unknown';
    final modelInfo = ModelRegistry.get(model);
    _maxContextTokens = modelInfo.maxContextTokens;

    final lastAssistant = messages
        .where((m) => m.role == 'assistant')
        .lastOrNull;
    if (lastAssistant != null && lastAssistant.promptTokens > 0) {
      _contextTokens = lastAssistant.promptTokens;
    } else {
      _contextTokens = _estimateHistoryTokens(messages);
    }
  } catch (e, stackTrace) {
    errorMessage = ErrorHandler.handleError(e, stackTrace);
    state = ChatState.error;
  }

  notify();
}

int _estimateHistoryTokens(List<ChatMessage> history) {
  // 复用 ContextBudget 的字符长度估算法作为初始近似值
  final modelInfo = ModelRegistry.get(currentChat?.model ?? 'unknown');
  final budget = ContextBudget(modelInfo: modelInfo);
  var total = 0;
  for (final msg in history) {
    total += budget.estimateTokens(msg.content);
  }
  // 加上系统提示词 + 注入内容的固定开销（粗略按 5000 算）
  return total + 5000;
}
```

优先从 DB 读取最新助手消息的 `promptTokens` 作为精确初始值，DB 无数据时才用粗估。发送新消息收到真实 usage 后会立即覆盖。

#### 4.4.6 finalizeStreaming 中持久化 usage（Phase 2 可选）

### 4.5 状态层：ChatMessagesMixin 监听 usage

**文件**：`lib/providers/chat_provider/chat_messages_mixin.dart`

#### 4.5.1 sendMessage() 中的 stream.listen 新增分支

```dart
streamSubscription = stream.listen(
  (event) {
    switch (event) {
      case ChatTextEvent(:final token, :final isReasoning):
        // 现有逻辑
      case ChatUsageEvent(:final promptTokens, :final completionTokens,
          :final totalTokens, :final cachedTokens):
        onUsageReceived(promptTokens, completionTokens, totalTokens,
            cachedTokens: cachedTokens);
      case ChatToolCallsStartedEvent(:final toolCalls):
        // 现有逻辑
      case ChatToolCallCompletedEvent(...):
        // 现有逻辑
    }
    startTypingAnimation();
  },
  // ...
);
```

#### 4.5.2 设置 maxContextTokens

在 `sendMessage()` 开始流式前，根据当前模型设置 `maxContextTokens`：

```dart
final model = settings?.model ?? project.model;
final modelInfo = ModelRegistry.get(model);
setMaxContextTokens(modelInfo.maxContextTokens);
```

### 4.6 状态层：ChatProvider 暴露 getter

**文件**：`lib/providers/chat_provider.dart`

```dart
int get contextTokens => _contextTokens;          // 来自 ChatStreamingMixin
int get completionTokens => _completionTokens;     // 来自 ChatStreamingMixin
int get maxContextTokens => _maxContextTokens;     // 来自 ChatStreamingMixin
int? get cachedTokens => _cachedTokens;            // 来自 ChatStreamingMixin
double get contextUsageRatio =>
    _maxContextTokens > 0 ? _contextTokens / _maxContextTokens : 0.0;
double get cacheHitRate =>
    _cachedTokens != null && _contextTokens > 0
        ? _cachedTokens! / _contextTokens
        : 0.0;
```

### 4.7 UI 层：AppBar 进度指示器 + 气泡按钮改造

#### 4.7.1 AppBar 改造

**文件**：`lib/screens/chat/chat_app_bar.dart`

现有 AppBar actions 布局：`[🎧蓝牙] [⏹停止] [+新建]`

改造后：`[⟳17%进度] [🎧蓝牙(按需)] [+新建]`

- **移除停止按钮**：用户发送新消息即可中断，或切走对话/关闭 App
- **新增环形进度指示器**：放在 actions 最左侧（原停止按钮位置），不额外占用空间
- **蓝牙图标改为按需显示**：目前始终显示是为了调试/查看状态，改为仅当蓝牙设备已连接或语音模式激活时才显示；连接状态通过输入框区域的小指示点或其他非 AppBar 方式呈现（本次不实现，仅将默认行为改为隐藏）

```dart
// chat_app_bar.dart 改造
AppBar(
  leading: ...,  // 菜单/返回按钮不变
  title: _buildTitle(context),  // 原有标题逻辑不变
  centerTitle: true,
  actions: [
    // ⭐ 环形进度指示器（原停止按钮位置）
    Consumer<ChatProvider>(
      builder: (context, chatProvider, child) {
        // 用 context.select() 只监听比例变化，避免流式期间每个 token 都触发重建
        final ratio = context.select<ChatProvider, double>(
          (p) => p.contextUsageRatio,
        );
        final percent = (ratio * 100).round();
        final color = _getProgressColor(ratio);
        return GestureDetector(
          onTap: () => _showUsageDetail(context, chatProvider),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CustomPaint(
                  painter: _ContextProgressPainter(progress: ratio, color: color),
                ),
              ),
              const SizedBox(width: 2),
              Text('$percent%', style: TextStyle(fontSize: 11, color: color)),
            ]),
          ),
        );
      },
    ),
    // ⭐ 蓝牙图标：仅当蓝牙已连接或语音模式激活时显示
    if (isBluetoothConnected || isVoiceModeActive)
      _buildBluetoothIcon(context),
    // 停止按钮已移除
    IconButton(
      icon: const Icon(Icons.add),
      onPressed: onNewChat,
      tooltip: '新对话',
    ),
  ],
)
```

**空间分析**：移除停止按钮后空出1个位置，进度指示器正好填入，actions 总宽度基本不变。

**性能要点**：`context.select()` 仅在 `contextUsageRatio` 变化时重建，usage 每轮 API 调用仅触发 1 次（~数十秒间隔），不会随流式文本 token 高频重建。

#### 4.7.2 进度颜色阈值

| 进度      | 颜色            | 语义 |
| --------- | --------------- | ---- |
| 0% - 50%  | `Colors.green`  | 充裕 |
| 50% - 80% | `Colors.orange` | 注意 |
| > 80%     | `Colors.red`    | 紧张 |

#### 4.7.3 环形进度条 widget

采用 `CustomPaint` 自绘，不引入新依赖：

```dart
class _ContextProgressPainter extends CustomPainter {
  final double progress; // 0.0 ~ 1.0
  final Color color;

  static const double strokeWidth = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (min(size.width, size.height) - strokeWidth) / 2;

    final bgPaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, bgPaint);

    if (progress > 0) {
      final fgPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -pi / 2,
        2 * pi * progress.clamp(0.0, 1.0),
        false,
        fgPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_ContextProgressPainter oldDelegate) =>
      progress != oldDelegate.progress || color != oldDelegate.color;
}
```

#### 4.7.4 进度指示器点击交互

- **点击 AppBar 进度区域**：弹出 BottomSheet 显示详细信息：

  ```
  上下文用量详情
  ────────────────
  已用 Token    450,000 / 1,000,000
  输入 Token    380,000 (prompt)
  输出 Token     70,000 (completion)
  缓存命中      120,000 (26.7%)       ← 仅 DeepSeek 模型显示此行
  --- 或 ---
  缓存命中      —（当前模型不支持）   ← 非 DeepSeek 模型显示
  注：同一对话的连续请求，前缀匹配部分可命中 DeepSeek 缓存，不重复计费
  ```

#### 4.7.5 流式消息期间

流式期间 AppBar 进度实时更新（`onUsageReceived` → `notify()` → Consumer 重建），无特殊处理。停止按钮已移除，用户如需中断可直接发送新消息。

#### 4.7.6 气泡按钮改造

**文件**：`lib/screens/chat/chat_message_list.dart` 中的 `_AssistantMessageActions`

**改造前**：

```
[ 🔊 朗读 ] [ 📋 复制 ] [ ⭐ 收藏 ]
```

**改造后**：

```
[ 🔊 ] [ 📋 ] [ ⭐ ]     1.2K tokens
```

- 所有按钮去掉 `Text`，只保留 `Icon`
- 🔊 朗读：播报中图标为 `Icons.stop_circle_outlined` + `colorScheme.primary`（蓝色）；未播报为 `Icons.volume_up_outlined` + 默认灰色
- 📋 复制：`Icons.copy_outlined` + 默认灰色
- ⭐ 收藏：`Icons.star_outline` + 默认灰色
- 按钮区右侧新增 `completionTokens` 文字（如 `1.2K tokens`），数据来自消息模型的持久化字段

#### 4.7.7 单条消息 completionTokens 展示

```dart
// _AssistantMessageActions 中新增
if (completionTokens > 0)
  Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Text(
      formatTokens(completionTokens),  // 1234 → "1.2K tokens"
      style: TextStyle(fontSize: 10, color: colorScheme.onSurfaceVariant),
    ),
  ),
```

`formatTokens()` 抽到 `lib/utils/token_format.dart`（Views 只做 UI 渲染，格式化逻辑属于 utils）：

```dart
// lib/utils/token_format.dart
String formatTokens(int tokens) {
  if (tokens >= 1000000) return '${(tokens / 1000000).toStringAsFixed(1)}M tokens';
  if (tokens >= 1000) return '${(tokens / 1000).toStringAsFixed(1)}K tokens';
  return '$tokens tokens';
}
```

数据来源：从消息模型的 `completionTokens` 字段读取（流式结束后从 DB 加载，流式期间不显示）。

#### 4.7.8 数据绑定

`_AssistantMessageActions` 不再需要 `Consumer<ChatProvider>` 监听 `contextUsageRatio`（进度已移到 AppBar）。只需从消息模型读取 `completionTokens`：

```dart
_AssistantMessageActions(
  text: displayText,
  projectId: ...,
  completionTokens: message.completionTokens ?? 0,  // ← 新增参数
);
```

---

### 4.8 数据库持久化：消息级 usage

**涉及文件**：`lib/database/` 下的 Drift schema 和 DAO

#### 4.8.1 messages 表新增字段

```dart
// messages 表 drift schema
class Messages extends Table {
  // ... 原有字段 ...
  IntColumn get completionTokens => integer().withDefault(const Constant(0))();
  IntColumn get promptTokens => integer().withDefault(const Constant(0))();
}
```

#### 4.8.2 Drift migration

schema 版本 +1，`addColumn` 新增列，旧数据自动填充默认值 0：

```dart
onUpgrade: (migrator, from, to) async {
  if (from < NEW_VERSION) {
    await migrator.addColumn(messages, messages.completionTokens);
    await migrator.addColumn(messages, messages.promptTokens);
  }
},
```

旧聊天记录的这两个字段为 0，气泡不显示 token 文字，功能不受影响。

#### 4.8.3 写入时机

流式结束后，`finalizeStreaming()` 中将 `completionTokens` 和 `promptTokens` 写入该条消息的数据库记录：

```dart
// finalizeStreaming 中新增
await _messageDao.updateTokenUsage(
  messageId: savedMessageId,
  completionTokens: _completionTokens,
  promptTokens: _contextTokens,
);
```

#### 4.8.4 消息模型扩展

```dart
// ChatMessage 模型新增字段
final int completionTokens;
final int promptTokens;
```

---

## 5. 数据流时序图

```
用户发送消息
  │
  ▼
ChatMessagesMixin.sendMessage()
  │── setMaxContextTokens(modelInfo.maxContextTokens)
  │── repository.chatStreamWithTools() → Stream<ChatStreamEvent>
  │
  ▼
LlmClient.chatStream()
  │── 请求携带 streamOptions(includeUsage: true)
  │── await for (event in stream) { accumulator.add(event); yield TextTokenEvent; }
  │── 流结束 → accumulator.usage → yield UsageEvent(promptTokens, ...cachedTokens)
  │── 异常路径 → 也在 rethrow 前 yield UsageEvent（不丢失已收到的 usage）
  │── accumulator.hasToolCalls → yield ToolCallsEvent
  │
  ▼
ChatStreamMixin.chatStreamWithTools()
  │── 收到 UsageEvent → yield ChatUsageEvent(promptTokens, ...)
  │── 收到 ToolCallsEvent → yield ChatToolCallsStartedEvent
  │── 执行工具 → yield ChatToolCallCompletedEvent → 追加 tool results 到 messages
  │── 下一轮循环... → 再次收到 UsageEvent（覆盖上一轮）
  │
  ▼
ChatMessagesMixin.sendMessage() 的 stream.listen
  │── ChatUsageEvent → onUsageReceived(promptTokens, ...cachedTokens)
  │     │── _contextTokens = promptTokens
  │     │── _completionTokens = completionTokens
  │     │── _cachedTokens = cachedTokens（仅第一轮有意义）
  │     │── notify() → UI 重建
  │
  ▼
AppBar（chat_screen.dart）
  │── Consumer<ChatProvider>
  │     │── chatProvider.contextUsageRatio → 环形进度重绘
  │     │── chatProvider.cacheHitRate → 点击详情面板缓存命中率
  │
  ▼ （流式结束后）
finalizeStreaming()
  │── _messageDao.updateTokenUsage(completionTokens, promptTokens) → DB 持久化
  │── 气泡加载消息时从 DB 读取 completionTokens → 显示 "1.2K tokens"
  │
  ▼ （下一轮对话）
ContextBudget.allocate()
  │── 可用上次的 promptTokens 估算实际单位消耗
  │── 固定注入前缀顺序 → 提高缓存命中率
  │── maxHistoryTokens 传递到 _truncateHistoryByTokens()
```

---

## 6. 边界情况与降级处理

| 场景 | 处理方式 |
|------|----------|
| API 不返回 usage（streamOptions 未生效） | `accumulator.usage` 为 null → 不 yield UsageEvent → `_contextTokens` 保持初始值 0 → 进度显示 0% |
| 流式中途报错 | `catch` 块中在 rethrow 前内联 yield UsageEvent → 不丢失已收到的 usage 数据 |
| 异常后 stream.listen 行为 | `stream.listen()` 默认 `cancelOnError: true`，error 到达后 subscription 自动取消。但由于 UsageEvent 在 rethrow 之前 yield，listener 会先收到 UsageEvent 再收到 onError 回调，时序安全 |
| 多轮 tool call | 每轮收到 ChatUsageEvent 直接覆盖 `_contextTokens`，最后一轮的 promptTokens 即最终值 |
| 切换对话（无后台流） | `loadMessages()` 后从 DB 读取最新消息的 `promptTokens` 作为初始进度；若 DB 无数据则用 `ContextBudget.estimateTokens()` 粗估 |
| 后台流（切换到其他对话再回来） | `freezeWithoutNotify()` 不清除 `_contextTokens` 并写入 snapshot；`restoreStreamingState()` 从 `saved.contextTokens` 恢复 |
| 中途切换模型 | `setMaxContextTokens()` 检测窗口大小变化 → 按旧比例折算到新窗口并乘以 0.5 做保守估计 |
| 未知模型 | `ModelRegistry.get()` 返回 `maxContextTokens: 32000`，进度按此计算 |
| cachedTokens 为 null | `UsageEvent.cachedTokens` 为 null 时，详情面板显示 "—（当前模型不支持）" 而非 0.0% |
| completionTokens 为 null | `UsageEvent.completionTokens` 默认 0 |
| 进度 > 100% | `clamp(0.0, 1.0)` 防止环形溢出，但详情面板中的百分比保留实际值（如 103%）以警示超限 |
| `maxHistoryTokens` 未传递到截断层 | 修复同名类后 `ContextInjectionResult` 统一携带 `maxHistoryTokens`，确保传递链路完整 |
| 历史消息无 token 数据（migration 前的记录） | `completionTokens` 默认 0，气泡不显示 token 文字，功能不受影响 |

---

## 7. 涉及文件修改清单

| 文件路径                                                                  | 改动类型                                                                                  | 改动量 |
| ------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------- | ------ |
| `lib/services/llm_client.dart`                                            | 新增 `UsageEvent` 类 + `streamOptions` + `_buildUsageEvent` 方法 + catch 块 yield         | ~20行  |
| `lib/data/repositories/chat_repository/chat_stream.dart`                  | 新增 `ChatUsageEvent` 类 + switch 分支 yield `ChatUsageEvent` + 无工具版显式忽略          | ~20行  |
| `lib/utils/context_budget.dart`                                           | 统一 `ContextInjectionResult`（迁移字段）+ 新增基于 promptTokens 的校准方法               | ~15行  |
| `lib/data/repositories/chat_repository/conversation_context_builder.dart` | 删除同名类，改用统一的 `ContextInjectionResult`，返回 `maxHistoryTokens`                  | ~10行  |
| `lib/domain/models/message.dart`                                          | `_truncateHistory` → `_truncateHistoryByTokens` + `_estimateMessageTokens` + 固定前缀顺序 | ~35行  |
| `lib/domain/models/chat_streaming_state.dart`                             | 新增 `contextTokens` 字段                                                                 | ~5行   |
| `lib/providers/chat_provider/chat_streaming_mixin.dart`                   | 新增字段 + `onUsageReceived()` + snapshot 持久化 + 模型切换折算                          | ~25行  |
| `lib/providers/chat_provider/chat_messages_mixin.dart`                    | switch 新增 `ChatUsageEvent` 分支 + 设置 maxContextTokens + finalizeStreaming 写 DB       | ~15行  |
| `lib/providers/chat_provider.dart`                                        | 暴露 `contextTokens`/`completionTokens`/`maxContextTokens`/`contextUsageRatio`/`cacheHitRate` | ~10行 |
| `lib/screens/chat/chat_app_bar.dart`                                     | AppBar：移除停止按钮 + actions 新增环形进度 + 蓝牙改为按需显示 + 点击详情面板         | ~55行  |
| `lib/screens/chat/chat_message_list.dart`                                 | 按钮区去文字 + TTS 蓝色 + completionTokens 文字展示                                       | ~35行  |
| `lib/utils/token_format.dart`                                             | 新增 `formatTokens()` 工具函数                                                           | ~5行   |
| `lib/database/tables.dart`                                                | messages 表新增 `completion_tokens` / `prompt_tokens` 列                                  | ~5行   |
| `lib/database/database.dart`                                              | migration 版本 +1，addColumn 新增两列                                                    | ~5行   |
| `lib/database/daos/message_dao.dart`                                      | 新增 `updateTokenUsage()` 方法                                                            | ~8行   |
| `lib/domain/models/chat_message.dart`                                     | 新增 `completionTokens` / `promptTokens` 字段                                             | ~5行   |

**总改动量**：约 281 行，涉及 16 个文件。

---

## 8. Phase 划分

### Phase 1a：Usage 采集 + UI 展示 + DB 持久化（本次实现）

风险低、验证快、用户可感知。

| 事项 | 说明 |
|------|------|
| `streamOptions` 启用 | 已验证 openai_dart 5.0.0 支持 |
| UsageEvent 采集链路 | LlmClient → ChatStream → ChatProvider（含异常路径 yield） |
| AppBar 进度指示器 | 标题前环形进度 + 百分比 + 点击详情面板 |
| 移除停止按钮 | AppBar 停止生成按钮移除 |
| 气泡按钮改造 | 去文字 + TTS 蓝色 |
| 气泡 completionTokens 展示 | 助手气泡底部显示 `1.2K tokens` |
| DB 持久化 | messages 表新增 `completion_tokens`/`prompt_tokens`，流式结束后写入，加载时读取 |
| snapshot 持久化 usage | `ChatStreamingState` 保存 `contextTokens`，后台流切换不丢失 |
| 历史对话初始进度 | `loadMessages()` 后优先从 DB 读取最新消息的 `promptTokens`，无数据则粗估 |

**涉及文件**：`llm_client.dart`、`chat_stream.dart`、`chat_streaming_state.dart`、`chat_streaming_mixin.dart`、`chat_messages_mixin.dart`、`chat_provider.dart`、`chat_app_bar.dart`、`chat_message_list.dart`、`chat_message.dart`、`token_format.dart`、`database/tables.dart`、`database/database.dart`、`database/daos/message_dao.dart`，共 **13 个文件，约 220 行**。

### Phase 1b：上下文预算优化（1a 验证后）

依赖 1a 采集的真实 usage 数据作为输入。

| 事项 | 说明 |
|------|------|
| 同名类修复 | 统一 `ContextInjectionResult`，传递 `maxHistoryTokens` |
| 历史截断 token 驱动 | `_truncateHistoryByTokens` 替代按条数截断 |
| 固定前缀顺序 | 稳定内容在前，变动内容在后，提高缓存命中率 |

**涉及文件**：`context_budget.dart`、`conversation_context_builder.dart`、`message.dart`，共 **3 个文件，约 60 行**。

### Phase 2（后续）

| 事项 | 说明 |
|------|------|
| 真实 token 反推校准 | 用 `promptTokens` 反推历史消息实际 token 消耗，替换 `_estimateMessageTokens` 的固定参数 |
| 自动缓存策略调整 | 根据连续多轮的 `cachedTokens` 趋势，自动调整注入内容长度 |
| 历史消息摘要 | 当 token 预算不足时，用 LLM 对旧消息做摘要而非粗暴截断 |

---

## 9. 测试要点

### 9.1 单元测试

- `LlmClient.chatStream()` 流结束后正确 yield `UsageEvent`（含 `streamOptions` 参数验证）
- `LlmClient.chatStream()` 异常路径中也在 rethrow 前 yield `UsageEvent`
- `ChatStreamingMixin.onUsageReceived()` 正确更新 `_contextTokens` / `_completionTokens`，触发 `notify()`
- `contextUsageRatio` / `cacheHitRate` 计算正确（含 0 除保护）
- 多轮 usage 覆盖逻辑：第二次 `onUsageReceived` 应覆盖第一次的值
- `_truncateHistoryByTokens()` 在给定 token 预算内正确截断
- `_estimateMessageTokens()` 对不同长度内容返回合理估算值
- `formatTokens()` 格式化：0→`0 tokens`，999→`999 tokens`，1000→`1.0K tokens`，1234→`1.2K tokens`
- `MessageDao.updateTokenUsage()` 正确写入数据库

### 9.2 Widget 测试

- AppBar 进度指示器根据 `contextUsageRatio` 正确绘制弧度和百分比
- AppBar 进度指示器颜色随阈值变化（绿→橙→红）
- 点击 AppBar 进度区域弹出详情面板
- AppBar 停止按钮已移除
- `_AssistantMessageActions` 按钮区只渲染图标不渲染文字
- TTS 播报中：朗读图标为蓝色 + `Icons.stop_circle_outlined`
- TTS 未播报：朗读图标为灰色 + `Icons.volume_up_outlined`
- 气泡底部 `completionTokens` 正确显示（如 `1.2K tokens`），为 0 时不显示

### 9.3 集成测试

- 完整对话流程：发送消息 → 收到流式响应 → 流结束后 AppBar 进度更新、气泡显示 completionTokens
- 多轮对话：进度随对话轮次递增
- 切换对话后进度从 DB 恢复（读取最新消息的 promptTokens）
- DB 持久化：流式结束后 `completion_tokens`/`prompt_tokens` 写入 DB，重新加载后可读取
- DeepSeek 缓存：连续两次相同前缀的请求，`cachedTokens > 0`

---

## 10. 风险与已确认项

| 风险项                            | 状态      | 说明                                                                                        |
| --------------------------------- | --------- | ------------------------------------------------------------------------------------------- |
| `openai_dart 5.0.0 streamOptions` | ✅ 已确认 | `ChatCompletionCreateRequest` 原生支持 `StreamOptions(includeUsage: true)`                  |
| DeepSeek API 返回 usage           | ⚠️ 需实测 | 在请求中携带 `stream_options` 后，DeepSeek 应在最后一个 chunk 返回 usage                    |
| `cachedTokens` 字段               | ⚠️ 需实测 | `PromptTokensDetails.cachedTokens` 在 openai_dart 中定义为 `int?`，需确认 DeepSeek 是否填充 |
| 环形进度条性能                    | ✅ 无风险 | `CustomPaint` 仅在 usage 事件到达时触发重绘（每轮 API 调用仅 1 次），频率极低               |
| 同名类冲突                        | ✅ 已识别 | 设计方案中已明确修复方式                                                                    |
| Drift migration                    | ✅ 低风险 | `addColumn` + `withDefault(Constant(0))`，旧数据自动填充 0，不影响现有功能                 |
