# 修复思考过程显示 + 手机长截屏问题 实现计划

## 问题1：思考过程不显示

### 根因分析

根据 [DeepSeek 官方文档](https://api-docs.deepseek.com/zh-cn/guides/thinking_mode)，思考模式需要：
1. 请求时传入 `extra_body={"thinking": {"type": "enabled"}}` 开启思考模式
2. 流式响应中，思维链内容通过 `delta.reasoning_content` 返回，与 `delta.content` 同级

当前代码存在两个问题：
1. **请求未开启思考模式**：`LlmService.chatStream()` 没有传入 `thinking` 参数
2. **响应未解析 reasoning_content**：只读取了 `delta['content']`，完全忽略了 `delta['reasoning_content']`

### 用户新增需求

需要在聊天框底部增加一个**深度思考开关**（类似现有的联网搜索开关），只有当用户主动开启时，才在请求中发送 `thinking: enabled`。开关状态需要持久化保存。

参考现有联网搜索开关的实现（在 `VoiceComposer` 的 `_showPlusMenu` 中）。

## 问题2：手机长截屏按钮灰色

### 根因分析

手机系统（Android/iOS）的长截屏功能依赖于检测可滚动视图（ScrollView/ListView）。当前 `flutter_chat_ui` 的 `ChatAnimatedList` 使用了自定义的滚动和动画机制，可能：
1. 不是一个标准的 `ScrollView`/`ListView`
2. 使用了 `CustomScrollView` 或 `Sliver` 但系统无法识别为可滚动
3. 动画机制干扰了系统对滚动容器的检测

### 修复方案

在 `chatAnimatedListBuilder` 中给 `ChatAnimatedList` 添加 `physics` 参数，使用标准的 `AlwaysScrollableScrollPhysics`，让系统识别这是一个可滚动区域：

```dart
ChatAnimatedList(
  scrollController: _scrollController,
  itemBuilder: itemBuilder,
  insertAnimationDuration: Duration.zero,
  removeAnimationDuration: Duration.zero,
  physics: const AlwaysScrollableScrollPhysics(),
)
```

## 实现步骤

### Step 1: Settings 模型增加深度思考开关
修改 `lib/domain/models/settings.dart`：
- `AppSettings` 增加 `bool deepThinkingEnabled` 字段，默认 `false`
- 更新 `copyWith`、`toMap`、`fromMap`

### Step 2: VoiceComposer 增加深度思考开关UI
修改 `lib/widgets/voice_composer.dart`：
- 增加 `_deepThinkingEnabled` 状态变量
- 在 `_showPlusMenu` 底部菜单中增加"深度思考"开关项（在联网搜索下方）
- 开关状态从 `SettingsProvider` 读取并保存
- 通过回调将开关状态传递给 `ChatScreen`

### Step 3: ChatScreen 传递深度思考状态
修改 `lib/screens/chat_screen.dart`：
- `VoiceComposer` 增加 `deepThinkingEnabled` 和 `onDeepThinkingChanged` 参数
- 将深度思考状态传递给 `chatProvider.sendMessage()`

### Step 4: ChatProvider 传递深度思考状态
修改 `lib/providers/chat_provider.dart`：
- `sendMessage()` 增加 `bool deepThinkingEnabled` 参数
- 将状态传递给 `_repository.chatStream()` / `_repository.chatStreamWithTools()`

### Step 5: ChatRepository 传递深度思考状态
修改 `lib/data/repositories/chat_repository.dart`：
- `chatStream()` 和 `chatStreamWithTools()` 增加 `deepThinkingEnabled` 参数
- 将 `extra_body: {"thinking": {"type": "enabled"}}` 传递给 LLM 请求（当开关开启时）

### Step 6: LlmService 支持思考模式
修改 `lib/services/llm_service.dart`：
- `chatStream()` 增加 `bool? deepThinkingEnabled` 参数
- 请求 data 中根据参数添加 `extra_body`
- 解析 `delta['reasoning_content']` 并包裹在 `<think>` 标签中 yield

### Step 7: 修复长截屏问题
修改 `lib/screens/chat_screen.dart`：
- 在 `ChatAnimatedList` 中添加 `physics: const AlwaysScrollableScrollPhysics()`

### Step 8: 验证
- 验证深度思考开关UI是否正常
- 验证开关开启后思考过程是否正确显示
- 验证开关关闭后不显示思考过程
- 验证长截屏按钮是否可用
- 运行 `flutter analyze`

## 文件变更清单

| 文件 | 操作 | 说明 |
|------|------|------|
| `lib/domain/models/settings.dart` | 修改 | 增加 deepThinkingEnabled 字段 |
| `lib/widgets/voice_composer.dart` | 修改 | 增加深度思考开关UI |
| `lib/screens/chat_screen.dart` | 修改 | 传递状态 + 添加 physics |
| `lib/providers/chat_provider.dart` | 修改 | 传递深度思考状态 |
| `lib/data/repositories/chat_repository.dart` | 修改 | 传递深度思考状态 |
| `lib/services/llm_service.dart` | 修改 | 开启思考模式 + 解析 reasoning_content |
