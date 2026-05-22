# P6：语音指令系统

> 依赖：无 | 前置：VoiceChatOrchestrator + TtsProvider
> 数据库迁移：无 | 预估新增文件：2 | 预估修改文件：2

---

## 执行须知

- **设计原则**：只有 LLM 通过 tool calling 做不到的纯客户端操作，才走语音指令拦截。能通过 LLM tool 完成的操作（撤回、切换项目等）不走语音指令。
- **关键现有代码**：
  - `lib/providers/voice_chat_orchestrator.dart` — ASR 结果处理链 `_onAsrResult` → `_processWithLlm`，需在之间插入指令检查
  - `lib/services/new_topic_intent_service.dart` — 已有新话题意图检测，将被 VoiceCommandParser 替代
  - `lib/providers/tts_provider.dart` — TTS 语速调整入口

---

## 目标

实现 3 个 LLM 无法通过 tool calling 完成的纯客户端语音指令。

---

## 指令清单

| 指令           | 触发词（精确/包含匹配）                                                                                                              | 行为                        |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------ | --------------------------- |
| `newTopic`     | "新话题"、"新建对话"、"新对话"、"重新开始"、"重来"、"新聊天"、"新建聊天"、"换个话题"、"清空对话"、"清空聊天"、"清除对话"、"清空历史" | 创建新 Chat，如有余文则忽略 |
| `adjustSpeed`  | "快一点"、"再快一点"、"更快"、"慢一点"、"再慢一点"、"更慢"、"语速快点"、"语速慢点"                                                   | TTS rate ±0.1，范围 0.5~2.0 |
| `stopSpeaking` | "别说了"、"闭嘴"、"停止"、"别念了"、"静音"、"别播了"、"停下"                                                                         | 停止 TTS 播放，不发 LLM     |

---

## 步骤清单

### Step 1：VoiceCommand 枚举 + parseVoiceCommand

**文件**：`lib/services/voice_command_parser.dart`（新建）

```dart
enum VoiceCommand { newTopic, adjustSpeed, stopSpeaking }

VoiceCommand? parseVoiceCommand(String text) {
  // 1. 文本长度 > 10 字 → 跳过
  // 2. 精确匹配
  // 3. 包含匹配（文本中包含触发词）
  // 4. 编辑距离模糊匹配（距离 ≤ 1，处理 ASR 识别误差）
  // adjustSpeed 还需返回 direction: faster/slower
}
```

### Step 2：VoiceCommandExecutor

**文件**：`lib/services/voice_command_executor.dart`（新建）

```dart
class VoiceCommandExecutor {
  Future<void> execute(VoiceCommand command, {
    required VoiceChatOrchestrator orchestrator,
    SpeedDirection? speedDirection,
  });
}
```

- `newTopic` → 调 orchestrator 的 `_handleNewTopicIntent()`（现有方法）
- `adjustSpeed` → 调 TtsProvider 调整 rate，TTS 播报"语速已调整为 x.x 倍"
- `stopSpeaking` → 调 TtsProvider.stop()，不恢复 VAD（已在 silence 状态）

### Step 3：VoiceChatOrchestrator 集成

**文件**：`lib/providers/voice_chat_orchestrator.dart`（修改）

在 `_onAsrResult` 中，nonsense filter 之后、`_newTopicIntent` 之前插入：

```dart
void _onAsrResult(String asrText) {
  // ... 现有 noise filter ...

  final command = parseVoiceCommand(textToSend);
  if (command != null) {
    _commandExecutor.execute(command, orchestrator: this, ...);
    // 指令执行后重置为 listening 状态
    return;
  }

  // 非指令，继续现有流程（_newTopicIntent → _processWithLlm）
  // ...
}
```

同时移除 `_newTopicIntent` 相关代码（被 VoiceCommandParser 替代）。

### Step 4：清理 NewTopicIntentService

**文件**：`lib/providers/voice_chat_orchestrator.dart`（修改）

- 移除 `_newTopicIntent` 字段
- 移除 `import 'new_topic_intent_service.dart'`
- `_onAsrResult` 中的 `_newTopicIntent.isNewTopicIntent()` 改为走 VoiceCommandParser

`NewTopicIntentService` 文件本身保留不删（遵守改动最小化原则，它是独立的）。

---

## 测试

- parseVoiceCommand 精确/包含/模糊匹配测试
- 排除逻辑测试（长文本不匹配）
- adjustSpeed 方向解析测试
- VoiceCommandExecutor 各指令测试

---

## 验证

```bash
dart format . && flutter analyze && flutter test
```
