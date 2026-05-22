# P6：语音指令系统

> 依赖：P0（文档操作）+ P1（场景预设）| 前置：VoiceChatOrchestrator
> 数据库迁移：无 | 预估新增文件：2 | 预估修改文件：2
> ⚠️ 无架构差异，语音指令解析/执行是独立服务，按原计划执行。需确认 VoiceChatOrchestrator 中 ASR 结果处理的实际方法名。

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 7 章（语音指令系统）
- **步骤必须按序执行**：Step 1→2→3→4→5→6
- **设计原则**：只有纯操作指令走规则匹配，需要理解上下文的指令（收藏/整理）走 tool calling（已在 P0/P2 实现）
- **关键现有代码**：
  - `lib/providers/voice_chat_orchestrator.dart` — ASR 结果当前直接发给 chatProvider.sendMessage()，需在之前插入指令检查
  - `lib/services/new_topic_intent_service.dart` — 已有新话题意图检测，可参考其模式
- **前置产出**：
  - P0：DocumentService（撤回/diff 指令需要）
  - P1：SceneType 切换（切换模式指令需要）
  - P2：MemoryService search（"继续上次"指令需要）

---

## 目标

实现息屏下的语音操作指令，用户通过蓝牙耳机按键+语音执行操作（切换模式、撤回、查看修改等）。

**设计原则**：只有纯操作指令走规则匹配，需要理解上下文的指令（收藏/整理）走 tool calling。

---

## 步骤清单

### Step 1：VoiceCommand 枚举 + parseVoiceCommand

**文件**：`lib/services/voice_command_parser.dart`（新建）

```dart
enum VoiceCommand {
  switchToCreation,
  switchToExploration,
  switchToLearning,
  saveDocument,
  openDocument,
  continuePrevious,
  newTopic,
  undoChange,
  showDiff,
}

VoiceCommand? parseVoiceCommand(String text) {
  // 精确匹配 + 别名匹配 + 编辑距离模糊匹配
  // ...
  return null;
}
```

### Step 2：指令匹配逻辑

**文件**：`lib/services/voice_command_parser.dart`

**匹配策略**：
1. 精确匹配：文本完全等于指令关键词
2. 包含匹配：文本包含指令关键词
3. 别名匹配：每个指令有多个别名（如"切换创作"/"开始创作"/"创作模式"）
4. 编辑距离模糊匹配：处理 ASR 识别误差（距离 ≤ 2）

**排除逻辑**：
- 文本长度 > 20 字 → 很可能是对话内容，不匹配指令
- 匹配到指令但剩余文本很多 → 可能是"在对话中提到指令关键词"，不匹配

### Step 3：指令执行器

**文件**：`lib/services/voice_command_executor.dart`（新建）

```dart
class VoiceCommandExecutor {
  Future<void> execute(VoiceCommand command, {
    required ChatProvider chatProvider,
    required ProjectProvider projectProvider,
    required VoiceChatOrchestrator orchestrator,
    String? argument, // 如文档名
  }) async {
    switch (command) {
      case VoiceCommand.switchToCreation:
        // 切换场景预设为创作
      case VoiceCommand.undoChange:
        // 调用 DocumentService 恢复最近快照
      case VoiceCommand.showDiff:
        // 计算最近 diff → TTS 播报摘要
      // ...
    }
  }
}
```

### Step 4：VoiceChatOrchestrator 集成

**文件**：`lib/providers/voice_chat_orchestrator.dart`（修改）

在 ASR 结果处理链中，先检查指令再发给 LLM：

```dart
// ASR 识别完成后的处理
void _onAsrResult(String text) {
  final command = parseVoiceCommand(text);
  if (command != null) {
    _commandExecutor.execute(command, ...);
    // TTS 播报执行结果，如"已切换到创作模式"
    return;
  }
  // 非指令，正常发送给 LLM
  _chatProvider.sendMessage(text);
}
```

### Step 5："打开文档" 指令的参数解析

"打开大纲" → 需要解析出文档名"大纲"。

**策略**：
- 指令模板："打开{文档名}"
- 匹配到"打开"前缀后，剩余文本作为文档名
- 在项目文档列表中模糊匹配（文档名包含关键词即可）

### Step 6："继续上次" 指令的记忆搜索

"继续上次大纲" → 搜索记忆 → 找到匹配主题 → 切换。

**依赖**：P2 记忆系统

**流程**：
1. 提取关键词（"大纲"）
2. 搜索记忆/对话摘要
3. 找到匹配 → 切换到对应 Project + Chat
4. 未找到 → TTS "没找到相关的历史对话"

---

## 测试

- parseVoiceCommand 各种指令匹配测试
- 编辑距离模糊匹配测试
- 排除逻辑测试（长文本不匹配）
- 指令执行器各指令测试

---

## 验证

```bash
dart format . && flutter analyze && flutter test
```
