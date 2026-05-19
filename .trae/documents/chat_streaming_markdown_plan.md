# 聊天框流式 Markdown 渲染实现计划

## 问题描述

当前聊天框存在两个问题：
1. **流式显示效果缺失**：发送消息后，AI 回复会立刻显示几个字，然后等待好几秒才显示全部内容，没有流畅的打字机/流式效果。
2. **不支持 Markdown 渲染**：大模型返回的是 Markdown 格式内容，但当前使用 `SelectableText` 纯文本渲染，无法正确显示粗体、列表、代码块等格式。
3. **Markdown 截断问题**：流式响应过程中，Markdown 语法可能被截断（如未闭合的 `**`、未闭合的代码块），导致渲染闪烁或格式错乱。

## 当前架构分析

### 关键文件
- `lib/screens/chat_screen.dart` — 聊天页面，使用 `flutter_chat_ui` 的 `Chat` 组件
- `lib/providers/chat_provider.dart` — 聊天状态管理，通过 `Stream<String>` 接收 LLM token
- `lib/services/llm_service.dart` — LLM 服务，SSE 流式解析
- `lib/widgets/chat_bubble.dart` — 自定义气泡组件（当前未在 chat_screen 中使用）

### 当前流式逻辑
1. `ChatProvider.sendMessage()` 调用 `LlmService.chatStream()` 获取 `Stream<String>`
2. 每个 token 通过 `_currentStreamingContent += token` 累积
3. `ChatScreen` 通过 `StreamSubscription<ChatProvider>` 监听状态变化
4. 流式中：调用 `_updateStreamingContent(content)` 更新占位消息到 `ChatController`
5. 流式结束：移除占位消息，加载完整消息列表

### 当前消息渲染
在 `chat_screen.dart` 的 `textMessageBuilder` 中，使用 `SelectableText` 直接渲染纯文本：
```dart
SelectableText(
  message.text,
  style: TextStyle(...),
)
```

## 技术方案选型

经过调研，选择 **`flutter_markdown_plus` + 自定义流式动画** 的组合方案：

| 方案 | 优点 | 缺点 | 结论 |
|------|------|------|------|
| `flutter_streaming_text_markdown` | 专为 LLM 流式设计，内置打字机动画 | 包较新、社区生态小、与 `flutter_chat_ui` 集成复杂 | ❌ 不适用 |
| `flutter_markdown_plus` | Google 官方 `flutter_markdown` 的社区维护版，成熟稳定，周下载 27万+ | 本身不处理流式动画 | ✅ 选用 |
| `flutter_smooth_markdown` | 功能丰富，支持流式 | 包较新，功能过重 | ❌ 不适用 |

### 核心策略
1. **Markdown 渲染**：使用 `flutter_markdown_plus` 的 `MarkdownBody` 替换 `SelectableText`
2. **流式打字效果**：不依赖第三方流式动画包，而是在 `ChatProvider` 层引入**字符级节流**，控制 token 推送频率，配合 `flutter_chat_ui` 的列表更新实现自然的"逐字显现"效果
3. **Markdown 截断处理**：在流式过程中对未闭合的 Markdown 标记进行**自动补全**，确保渲染不闪烁

## 实现步骤

### Step 1: 添加依赖
在 `pubspec.yaml` 中添加 `flutter_markdown_plus`：
```yaml
dependencies:
  flutter_markdown_plus: ^1.0.7
```

### Step 2: 创建 Markdown 截断修复工具
新建 `lib/utils/markdown_sanitizer.dart`：
- 功能：对流式中的不完整 Markdown 文本进行临时补全
- 处理场景：
  - 未闭合的 `**` / `__`（粗体）
  - 未闭合的 `*` / `_`（斜体）
  - 未闭合的 `` ` ``（行内代码）
  - 未闭合的 ` ``` `（代码块）
  - 未闭合的 `[`（链接）
  - 未闭合的 `$`（LaTeX，如需要）
- 原则：只添加临时闭合标记，不改变原始内容长度显示逻辑

### Step 3: 修改 ChatProvider 实现字符级流式推送
在 `lib/providers/chat_provider.dart` 中：
- 将 `_currentStreamingContent += token` 改为**字符缓冲区**
- 引入 `Timer` 或 `Stream.periodic`，以固定间隔（如每 30~50ms）推送一个字符到 `_currentStreamingContent`
- 保持 `stream` 通知机制不变，让 UI 层无感知
- 流式结束时，一次性将剩余缓冲区内容全部推出

### Step 4: 修改 ChatScreen 的消息渲染
在 `lib/screens/chat_screen.dart` 的 `textMessageBuilder` 中：
- 用户消息：保持 `SelectableText`（用户输入是纯文本）
- AI 消息：使用 `MarkdownBody` 渲染
- 流式占位消息：使用 `MarkdownBody` + `markdownSanitizer` 处理截断

```dart
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

// 在 textMessageBuilder 中
final isStreamingMessage = message.id == _streamingPlaceholderId;
final displayText = isStreamingMessage
    ? MarkdownSanitizer.sanitize(message.text)
    : message.text;

// AI 消息使用 MarkdownBody
MarkdownBody(
  data: displayText,
  styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
    p: TextStyle(
      color: isSentByMe ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
      fontSize: 15.0,
    ),
    // 其他样式覆盖...
  ),
)
```

### Step 5: 样式适配
确保 `MarkdownBody` 的样式与当前气泡主题一致：
- 文本颜色：用户消息 `onPrimary`，AI 消息 `onSurface`
- 代码块背景色、字体大小适配
- 列表缩进、标题大小等保持协调

### Step 6: 验证与测试
- 验证流式打字效果是否平滑
- 验证 Markdown 格式（粗体、列表、代码块、链接）是否正确渲染
- 验证流式过程中 Markdown 截断是否导致闪烁
- 验证历史消息（非流式）Markdown 渲染是否正常
- 运行 `flutter analyze` 检查代码规范

## 风险与注意事项

1. **flutter_chat_ui 兼容性**：`flutter_chat_ui` 的 `textMessageBuilder` 返回的 widget 会被包裹在列表项中，需确保 `MarkdownBody` 不会产生额外的 padding/margin 导致布局异常。
2. **性能**：`MarkdownBody` 每次内容更新都会重新解析 Markdown。流式过程中更新频繁，但由于内容量小（逐字增加），性能影响可接受。如遇到卡顿，可考虑节流渲染频率。
3. **SelectableText 替代**：`flutter_markdown_plus` 支持 `selectable` 参数，可开启文本选择功能。
4. **依赖冲突**：`flutter_markdown_plus` 依赖 `markdown` 包，与现有依赖无冲突。

## 文件变更清单

| 文件 | 操作 | 说明 |
|------|------|------|
| `pubspec.yaml` | 修改 | 添加 `flutter_markdown_plus` 依赖 |
| `lib/utils/markdown_sanitizer.dart` | 新建 | Markdown 截断修复工具 |
| `lib/providers/chat_provider.dart` | 修改 | 字符级流式推送逻辑 |
| `lib/screens/chat_screen.dart` | 修改 | 替换消息渲染为 MarkdownBody |
