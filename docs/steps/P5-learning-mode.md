# P5：学习模式 + ask_question 展示型 Tool

> 依赖：P1（场景预设） | 关键：非阻断式提问
> 数据库迁移：无 | 预估新增文件：0~1 | 预估修改文件：3~4
> ⚠️ 设计决策：ask_question 为即时返回的展示型 tool，不阻断对话流

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 4 章（学习模式）
- **步骤必须按序执行**：Step 1→2→3，无架构变更，步骤间无依赖
- **关键现有代码**：
  - `lib/services/tool_executor.dart` — ToolExecutor.execute() 当前所有 tool 同步返回
  - `lib/services/tool_definitions.dart` — ToolDefinitions.getEnabledTools() 决定启用哪些工具
  - `lib/config/scene_templates.dart` — 学习模式预设（P1 已创建）
- **前置产出**：
  - P1：SceneType.learning + learning 模式预设
  - P2：MemoryService + search_memory tool（学习模式可用）

---

## 目标

1. 实现 ask_question tool，AI 能向用户出引导性问题（即时返回，不等待用户回复）
2. 亮屏下渲染可点选的选项按钮（纯 UI 层，点击后走正常输入发送）

---

## 设计决策：非阻断式提问

阻断式等待（Completer + waitingChoice 状态）在手机语音场景下不适用：

- **息屏**：TTS 播完选项后用户记不住，说出"第几个"不现实
- **亮屏**：语音说出自己的想法比点选更自然
- **架构代价**：引入异步回调、Completer 泄漏风险、VAD/TTS 冲突、取消传播等一整串复杂度

改为即时返回模式，options 的作用分两种场景：

- **亮屏**：渲染可点选的选项按钮，用户点击 = 自动发送该选项文本（免说话免打字）
- **息屏**：TTS 播报选项内容供参考，用户自由语音回复（LLM 自行理解，不要求与选项一致）

```
AI 调用 ask_question(text="哪个更合理？", options=["牛顿力学","相对论","量子力学"])
  → Tool 即时返回 "已向用户提问"
  → AI 继续生成回复，正常结束本轮
  → 亮屏：Chat bubble 渲染问题 + 3个可点选按钮
  → 息屏：TTS 播报问题及选项
  → 用户回复（点击按钮 / 语音说出想法 / 打字） → 正常对话流
  → LLM 在上下文中理解回复（它知道自己问了什么）
```

无需修改 VoiceChatOrchestrator、ChatStreamMixin、ConversationMode。

---

## 步骤清单

### Step 1：ask_question Tool 定义与执行

**文件**：`lib/services/tool_definitions.dart`（修改）— 新增 askQuestionTool 工具定义

**文件**：`lib/services/tool_executor.dart`（修改）— 新增 ask_question 执行分支

**Tool 定义**：

```json
{
  "name": "ask_question",
  "description": "向用户提出引导性问题，问题会展示在对话中。用户自由回复，不阻断对话流。",
  "parameters": {
    "type": "object",
    "properties": {
      "text": { "type": "string", "description": "问题文本" },
      "options": {
        "type": "array",
        "description": "可选的参考选项，亮屏下渲染为可点选按钮",
        "items": {
          "type": "object",
          "properties": {
            "id": { "type": "string" },
            "label": { "type": "string" }
          }
        }
      }
    },
    "required": ["text"]
  }
}
```

关键点：
- `options` 可选，非必需——AI 可以只问不给选项（开放性问题）
- 去掉 `allow_custom`——用户始终可以自由回复，不需要显式控制

**Tool 执行**（在 ToolExecutor.execute() 中新增分支）：

```dart
if (tc.name == 'ask_question') {
  final text = args['text'] as String;
  final options = (args['options'] as List?)?.map((o) => o as Map<String, dynamic>).toList();
  // 即时返回，不等待用户
  results.add(ToolExecutionResult(
    toolCallId: tc.id,
    toolName: tc.name,
    result: '已向用户提问：$text',
    success: true,
  ));
}
```

仅在学习模式（SceneType.learning）下启用。

### Step 2：学习模式场景预设细化

**文件**：`lib/config/scene_templates.dart`（修改）

学习模式预设的 systemPrompt 增强：
- 苏格拉底式引导策略：用 ask_question 提问，问题融入对话流，等待用户自然回复
- 定期回顾确认理解
- 使用 search_memory 查找用户之前的学习记录
- 提示 AI：提问时给出选项辅助理解，但用户可能自由回复，需自行理解上下文中的回复

enabledTools 增加：`ask_question`

### Step 3：亮屏选项按钮 UI（可选）

**文件**：Chat bubble 相关 widget（修改或新增）

- AI 消息中包含 ask_question 的 tool call 结果时，渲染可点选的选项按钮
- 用户点击按钮 → 将选项 label 填入输入框 → 走正常发送流程
- 纯 UI 层逻辑，不涉及架构变更

此步骤可与 Step 1-2 并行，或作为后续优化。

---

## 测试

- ask_question tool 格式测试（定义合法性）
- ask_question 即时返回测试（不阻塞、无异步等待）
- 学习模式下 ask_question 启用/其他模式下不启用测试

---

## 验证

```bash
dart format . && flutter analyze && flutter test
```
