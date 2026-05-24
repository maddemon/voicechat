# 聊天框流式效果修复 + 深色主题样式优化 + 思考过程折叠功能 实现计划

## 问题描述

### 问题1：流式响应效果仍不流畅
用户反馈：发送消息后，AI 回复还是"显出几个字，然后等几秒全部显示出来"，没有实现真正的逐字打字机效果。

**根因分析**：
- `LlmService.chatStream()` 中，LLM API 返回的 token 本身就是**批量字符**（如一次返回 "好的！我来"），不是单个字符
- 这些批量 token 先被 `_tokenBuffer.write(token)` 写入缓冲区
- `_startTypingAnimation()` 的 Timer 每 40ms 只取 2 个字符，但 token 到达的频率远低于 Timer 的消费速度
- 结果：第一批 token（如 10 个字符）被快速逐字显示，然后缓冲区空了，Timer 停止；等几秒后下一批 token 到达，再次快速显示
- **本质上不是"逐字显示"，而是"逐 batch 显示"**

### 问题2：深色主题下 Markdown 元素样式不佳
从截图可见：
- `hr`（分割线）颜色过亮/突兀
- 代码块背景色与气泡背景色太接近，缺乏区分度
- 引用块（blockquote）背景色在深色主题下可能不协调
- 任务列表（checkbox）样式可能需要调整

### 问题3：思考过程折叠功能
用户希望实现类似 DeepSeek/ChatGPT 的"正在思考..."功能：
- 模型回复前有一段思考过程（reasoning）
- 默认折叠，显示"正在思考..."或"已思考 X 秒"
- 点击后展开查看思考内容

## 技术方案

### 方案1：修复流式打字效果

**核心思路**：将 LLM 返回的批量 token 进一步拆分为单个字符流，确保每个字符都能被独立推送。

在 `ChatProvider` 中：
1. 保留 `_tokenBuffer` 接收原始 token
2. `_startTypingAnimation()` 改为**字符级拆分**：将 buffer 中的内容按单个字符逐个推出
3. 调整 Timer 间隔为 30ms，每次推出 1 个字符，营造真实的打字机效果
4. 关键：token 到达时立即拆分为字符队列，而不是保持批量

```dart
// 改进后的逻辑
void _startTypingAnimation() {
  if (_typingTimer?.isActive ?? false) return;
  _typingTimer = Timer.periodic(
    const Duration(milliseconds: 30),
    (timer) {
      final bufferText = _tokenBuffer.toString();
      if (bufferText.isEmpty) {
        timer.cancel();
        return;
      }
      // 每次只取 1 个字符
      final char = bufferText.substring(0, 1);
      final remaining = bufferText.substring(1);
      _currentStreamingContent += char;
      _tokenBuffer
        ..clear()
        ..write(remaining);
      _notify();
    },
  );
}
```

### 方案2：深色主题 Markdown 样式优化

在 `chat_screen.dart` 的 `MarkdownStyleSheet` 中，针对深色主题优化以下元素：

| 元素 | 当前问题 | 优化方案 |
|------|---------|---------|
| `hr` | 颜色突兀 | 使用 `theme.dividerColor` 或低透明度灰色 |
| 代码块 | 背景与气泡太接近 | 使用更深的背景色 `surfaceContainer` 或添加边框 |
| 行内代码 | 同上 | 调整背景色和文字颜色 |
| 引用块 | 背景色不协调 | 使用左侧边框线 + 轻微背景色替代大面积背景 |
| 任务列表 | checkbox 颜色可能不对 | 确保使用主题色 |

通过检测 `theme.brightness == Brightness.dark` 动态调整样式。

### 方案3：思考过程折叠功能

**数据层设计**：

当前 `ChatMessage` 模型只有 `content` 字段。需要增加 `reasoningContent` 字段存储思考过程。

但当前数据库表 `Messages` 没有该字段。考虑到：
1. 不是所有模型都返回思考过程（DeepSeek-R1、Claude 3.7 Sonnet 等支持）
2. 思考过程是流式返回的，格式通常为 `<think>...</think>` 或 `reasoning_content` 字段
3. 数据库迁移会增加复杂度

**简化方案**：
- 不修改数据库表，在 `ChatMessage` 领域模型中增加 `reasoningContent` 字段（nullable）
- 历史消息中的思考过程直接存储在 `content` 中（用特殊标记包裹），或单独存储但不持久化到数据库
- **流式阶段**：在 `ChatProvider` 中实时解析 `<think>` 标签，分离 `reasoningContent` 和 `content`
- **UI 阶段**：在消息气泡中，如果有 `reasoningContent`，显示折叠面板

**UI 实现**：
- 使用 Flutter 内置的 `ExpansionTile` 或自定义 `AnimatedContainer` + `GestureDetector`
- 折叠状态：显示"正在思考..."（带旋转动画）或"已思考 X 秒 ▼"
- 展开状态：显示思考内容（用较淡的灰色、斜体样式）
- 思考内容也用 `MarkdownBody` 渲染

**LLM 响应解析**：
- DeepSeek-R1 等模型在流式响应中，思考内容包裹在 `<think>...</think>` 中
- 在 `LlmService.chatStream()` 或 `ChatProvider` 中解析并分离

```dart
// 解析示例
String _extractReasoning(String text) {
  final thinkMatch = RegExp(r'<think>(.*?)</think>', dotAll: true).firstMatch(text);
  return thinkMatch?.group(1) ?? '';
}

String _extractContent(String text) {
  return text.replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '').trim();
}
```

## 实现步骤

### Step 1: 修复流式打字效果
修改 `lib/providers/chat_provider.dart`：
- `_startTypingAnimation()` 中 `chunkSize` 从 2 改为 1
- Timer 间隔从 40ms 改为 30ms
- 确保 token 到达后立即被拆分为字符队列

### Step 2: 深色主题 Markdown 样式优化
修改 `lib/screens/chat_screen.dart`：
- 在 `textMessageBuilder` 中检测 `theme.brightness`
- 根据亮/暗主题分别配置 `MarkdownStyleSheet`
- 优化 hr、代码块、引用块、任务列表的样式

### Step 3: 思考过程数据解析
修改 `lib/providers/chat_provider.dart`：
- 增加 `_currentStreamingReasoning` 字段
- 在流式 token 累积时，实时检测 `<think>` 标签
- 分离思考内容和正式回复内容

修改 `lib/domain/models/message.dart`：
- `ChatMessage` 增加 `reasoningContent` 字段（nullable，不持久化到数据库）

### Step 4: 思考过程 UI 折叠面板
修改 `lib/screens/chat_screen.dart`：
- 在 AI 消息渲染中，如果有 `reasoningContent`，先渲染折叠面板
- 使用 `ExpansionTile` 或自定义组件实现折叠/展开
- 思考内容使用淡化样式（灰色、斜体、较小字号）

### Step 5: 验证与测试
- 验证流式效果是否真正逐字显示
- 验证深色主题下各 Markdown 元素样式
- 验证思考过程折叠/展开功能
- 运行 `flutter analyze`

## 文件变更清单

| 文件 | 操作 | 说明 |
|------|------|------|
| `lib/providers/chat_provider.dart` | 修改 | 修复流式打字效果 + 思考内容解析 |
| `lib/domain/models/message.dart` | 修改 | ChatMessage 增加 reasoningContent |
| `lib/screens/chat_screen.dart` | 修改 | 深色主题样式 + 思考折叠面板 |
| `lib/utils/markdown_sanitizer.dart` | 修改 | 增加 think 标签处理 |
