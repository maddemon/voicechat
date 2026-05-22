# P5：学习模式 + ask_question 异步 Tool 回调

> 依赖：P1（场景预设） | 关键：架构变更
> 数据库迁移：无 | 预估新增文件：0 | 预估修改文件：3
> ⚠️ 基于 P0 重构后的代码基线：工具执行在 ToolExecutor 中，异步回调需经过 ToolExecutor 而非 ChatStreamMixin

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 4 章（学习模式）+ 第 12 章（风险表-JSON可靠性）
- **步骤必须按序执行**：Step 1→2→3→4→5，其中 Step 1-2 是架构变更，必须先完成
- **这是唯一架构级变更**：引入异步 tool 回调机制（ChatStreamMixin ↔ VoiceChatOrchestrator），务必仔细测试
- **关键现有代码**：
  - `lib/services/tool_executor.dart` — ToolExecutor.execute() 当前所有 tool 都是同步返回 Future\<String\>
  - `lib/services/tool_definitions.dart` — ToolDefinitions.getEnabledTools() 决定启用哪些工具
  - `lib/providers/voice_chat_orchestrator.dart` — ConversationMode 当前：idle, listening, recording, processing, speaking
  - `lib/config/scene_templates.dart` — 学习模式预设（P1 已创建）
- **前置产出**：
  - P0：ToolExecutor 封装工具执行（非 ChatStreamMixin._executeToolCall）
  - P1：SceneType.learning + learning 模式预设
  - P2：MemoryService + search_memory tool（学习模式可用）

---

## 目标

1. 实现 ask_question tool，AI 能向用户出选择题
2. 实现异步 Tool 回调机制（ChatStreamMixin ↔ VoiceChatOrchestrator）

---

## 关键架构问题

`ask_question` 的结果需要等用户语音回复，不能像 `read_document` 一样同步返回。

当前 `ToolExecutor.execute()` 是同步返回 `Future<List<ToolExecutionResult>>`，但 ask_question 需要等待用户输入（异步跨多个组件）。

---

## 步骤清单

### Step 1：异步 Tool 回调架构

**文件**：`lib/services/tool_executor.dart`（修改）

⚠️ **架构变更**：P0 重构后工具执行在 `ToolExecutor` 中（非 ChatStreamMixin），异步回调需绑定在 ToolExecutor 上。

新增异步 tool 回调接口：

```dart
typedef AsyncToolCallback = Future<String> Function(
  String toolName,
  Map<String, dynamic> args,
);

class ToolExecutor implements ToolExecutorBase {
  // ... 现有字段
  AsyncToolCallback? onAsyncToolCall;  // P5 新增

  @override
  Future<List<ToolExecutionResult>> execute(
    Project project,
    List<CompletedToolCall> toolCalls,
  ) async {
    final results = <ToolExecutionResult>[];
    for (final tc in toolCalls) {
      try {
        final args = jsonDecode(tc.arguments) as Map<String, dynamic>;
        if (tc.name == 'ask_question') {
          // 交给 Orchestrator 处理，等待用户回复
          final result = await onAsyncToolCall?.call(tc.name, args) ?? '用户未回复';
          results.add(ToolExecutionResult(
            toolCallId: tc.id,
            toolName: tc.name,
            result: result,
            success: true,
          ));
        } else {
          // 现有同步工具...
        }
      } catch (e) { /* ... */ }
    }
    return results;
  }
}
```

### Step 2：VoiceChatOrchestrator 处理 ask_question

**文件**：`lib/providers/voice_chat_orchestrator.dart`（修改）

**前置修改**：ChatStreamMixin 需暴露 ToolExecutor 的访问。

当前 `ChatStreamMixin._toolExecutor` 是私有的，Orchestrator 无法直接访问。需要在 ChatStreamMixin 上暴露：

```dart
// lib/data/repositories/chat_repository/chat_stream.dart
ToolExecutor get toolExecutor => _toolExecutor;
```

Orchestrator 通过 `chatRepository.streamMixin.toolExecutor.onAsyncToolCall` 绑定回调。

**新增状态**：

```dart
enum ConversationMode {
  idle, listening, recording, processing, speaking,
  waitingChoice, // 新增：等待用户选择
}
```

**绑定回调**：
```dart
void _bindAsyncToolCallback() {
  _chatRepository.streamMixin.toolExecutor.onAsyncToolCall = _handleAsyncTool;
}

Future<String> _handleAsyncTool(String name, Map<String, dynamic> args) async {
  if (name == 'ask_question') {
    return _handleAskQuestion(args);
  }
  return '';
}
```

**_handleAskQuestion 流程**：
1. 解析 args：text, options, allowCustom
2. 切换状态到 waitingChoice
3. TTS 播报问题 + 逐条播报选项
4. 等待 Completer<String>（用户回复后 complete）
5. 返回用户选择的选项内容

**用户回复处理**：
- VAD 检测到语音 → ASR 识别 → 检查是否为选项数字
- 如果是数字且在选项范围内 → 映射为选项内容
- 否则 → 作为自由文本回复
- complete Completer，恢复 speaking 状态

### Step 3：ask_question Tool 定义

**文件**：`lib/services/tool_definitions.dart`（修改）— 新增 askQuestionTool 工具定义

**文件**：`lib/services/tool_executor.dart`（修改）— 已在 Step 1 中处理执行分支

```json
{
  "name": "ask_question",
  "description": "向用户提出选择题，用于苏格拉底式引导。",
  "parameters": {
    "type": "object",
    "properties": {
      "text": { "type": "string", "description": "问题文本" },
      "options": {
        "type": "array",
        "items": {
          "type": "object",
          "properties": {
            "id": { "type": "string" },
            "label": { "type": "string" }
          }
        }
      },
      "allow_custom": { "type": "boolean" }
    },
    "required": ["text", "options"]
  }
}
```

仅在学习模式（SceneType.learning）下启用。

### Step 4：学习模式场景预设细化

**文件**：`lib/config/scene_templates.dart`（修改）

学习模式预设的 systemPrompt 增强：
- 苏格拉底式引导策略
- 定期回顾确认理解
- 使用 ask_question 出选择题
- 使用 search_memory 查找用户之前的学习记录

enabledTools 增加：`ask_question`

### Step 5：打断处理

**问题**：waitingChoice 状态下用户可能打断。

**文件**：`lib/providers/voice_chat_orchestrator.dart`（修改）

- waitingChoice 状态下的 VAD 语音输入 → 视为选择回复（而非打断）
- 长按蓝牙按键 → 取消等待，complete 返回"用户取消"

---

## 测试

- ask_question tool 格式测试
- 异步回调流程测试（mock Completer）
- waitingChoice 状态下的打断测试
- 选项数字映射测试

---

## 验证

```bash
dart format . && flutter analyze && flutter test
```
