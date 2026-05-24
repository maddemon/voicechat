# VoiceChatOrchestrator 状态机改造方案

## 一、问题诊断

### 1.1 当前隐式状态空间

```
_mode:                    idle | listening | recording | processing | speaking   (5种)
_isBargeIn:               true | false                                                 (2种)
_isManualRecording:       true | false                                                 (2种)
_isVdaPaused:             true | false                                                 (2种)
_commandHandled:          true | false                                                 (2种)
_pendingSwitchProjectText: null | String                                                (2种—null表示无待处理，非null表示待切换项目)
```

理论组合：5 × 2 × 2 × 2 × 2 × 2 = **160 种**，代码无显式禁止非法路径。

> **补充说明**：`_pendingSwitchProjectText` 虽为 `String?` 类型，但其语义为布尔开关——
> 非 null 时 `_onAsrResult` 走项目切换分支（跳过命令解析和 LLM），null 时走正常路径。
> 它是隐式状态的一个维度，当前代码无守卫防止其在错误状态下被消费。

### 1.2 已确认的 Bug

- **`_commandHandled` 竞态**：打断时 `_executeBargeIn()` 不会重置 `_commandHandled`，
  打断后的首条 ASR 结果可能被丢弃（`_onVadSpeechStart` 不会在打断路径上被再次触发）
- **`_isBargeIn` 职责模糊**：同时表达"正在确认打断"和"打断已执行"两种语义，
  `onTtsPlaybackComplete` 用 `!_isBargeIn` 区分，但打断确认失败后 `_isBargeIn` 被重置为 false，
  时序上若 TTS complete 回调延迟到达，会被误判为"自然播完"
- **VAD 生命周期散落**：启动点 8 处、停止点 4 处、阈值调整 3 处，
  无集中管理，容易忘记恢复

### 1.3 UI 层契约（改造后必须保留）

| 属性/方法                     | 消费方                                   | 用途                       |
| ----------------------------- | ---------------------------------------- | -------------------------- |
| `mode` (ConversationMode)     | chat_app_bar, bluetooth_recording_banner | 图标颜色/banner 显隐与颜色 |
| `statusText` (String)         | bluetooth_recording_banner               | banner 文字                |
| `toggleConversationMode()`    | chat_app_bar                             | 蓝牙图标点击               |
| `pauseVdaForVoiceKeyboard()`  | chat_screen                              | 语音键盘启动暂停 VDA       |
| `resumeVdaForVoiceKeyboard()` | chat_screen                              | 语音键盘发送后恢复 VDA     |
| `recognizeFile()`             | chat_screen                              | 手动语音识别               |
| `ensureModelsReady()` 等      | asr_config_card, app.dart                | 模型状态                   |

**UI 层未直接消费**：`isBargeIn`、`isManualRecording`、`isVdaPaused`、`partialAsrText`
→ 改造可自由调整，不影响 UI。

---

## 二、新状态机设计

### 2.1 状态定义

```dart
enum ConvState {
  idle,               // 未进入对话模式。VAD=停, ASR=停, LLM=停, TTS=停
  listening,          // 等待用户说话。VAD=运行, ASR=待机, TTS=停
  recording,          // 用户正在说话。VAD=运行, ASR=转写中, TTS=停
  processing,         // LLM 生成回复。VAD=运行(可打断), ASR=停, LLM=流式中
  speaking,           // TTS 播放回复。VAD=运行(高阈值), ASR=停, TTS=播放中
  confirmingBargeIn,  // TTS 被打断，二次确认。VAD=运行, 噪音检测=运行
}
```

**关键语义变化**：

- `recording` 不区分 VAD 触发还是手动触发，统一为"用户正在说话"
- `confirmingBargeIn` 替代原来的 `_isBargeIn=true + mode=speaking` 组合

### 2.2 合法转换表

| 从                | 到                | 触发事件                      | 动作                             |
| ----------------- | ----------------- | ----------------------------- | -------------------------------- |
| idle              | listening         | enterConversationMode         | 初始化 VAD+ASR，启动 VAD 监听    |
| listening         | recording         | VAD speechStart               | 清空 ASR 缓冲                    |
| recording         | processing        | ASR 结果有效（非废话）        | 过滤废话，合并打断残留，发给 LLM |
| recording         | listening         | ASR 结果无效(废话)            | 重启 VAD（由 enterState 处理）   |
| processing        | speaking          | LLM 流结束                    | 保存消息，开始 TTS               |
| processing        | listening         | VAD speechStart(思考打断)     | 取消 LLM 流，清空缓冲            |
| speaking          | listening         | TTS 播放完毕                  | 恢复 VAD 正常阈值                |
| speaking          | confirmingBargeIn | VAD speechStart(TTS 期间人声) | 启动噪音二次确认                 |
| confirmingBargeIn | recording         | 二次确认通过(真人声)          | 停 TTS，保留 ASR 文本供合并      |
| confirmingBargeIn | speaking          | 二次确认未通过(噪音)          | 恢复 TTS 播放                    |
| any               | idle              | exitConversationMode          | 停 VAD、停 TTS、停 LLM、生成记忆 |

**关键变化**：`recording → processing` 的触发从"VAD speechEnd"改为"ASR 结果有效"。
VAD speechEnd 只 fire-and-forget 停止 VAD，不 transition。这样 recording 状态下
VAD 停止到 ASR 结果到达之间，不会出现"processing 但 LLM 未启动"的空窗期，
避免 VAD 重入误触发思考打断。

### 2.3 \_validTransitions 断言表

```dart
static const _validTransitions = <ConvState, Set<ConvState>>{
  ConvState.idle:              {ConvState.listening},
  ConvState.listening:         {ConvState.recording, ConvState.idle},
  ConvState.recording:         {ConvState.processing, ConvState.listening, ConvState.idle},
  ConvState.processing:        {ConvState.speaking, ConvState.listening, ConvState.idle},
  ConvState.speaking:          {ConvState.confirmingBargeIn, ConvState.listening, ConvState.idle},
  ConvState.confirmingBargeIn: {ConvState.recording, ConvState.speaking, ConvState.idle},
};

void _assertValidTransition(ConvState from, ConvState to) {
  final allowed = _validTransitions[from];
  if (allowed == null || !allowed.contains(to)) {
    throw StateError('非法状态转换: $from → $to');
  }
}
```

---

## 三、副作用绑定设计

### 3.1 enterState / exitState（拆分为 Sync + Async）

**设计原因**：`_transitionTo` 从同步回调（stream listener）中调用，不能在 await
期间让 `_state` 处于旧值。解决方案：同步部分立即更新状态，异步副作用 fire-and-forget。

```dart
// ============ 同步部分：立即执行，不阻塞状态更新 ============

void _enterStateSync(ConvState state) {
  switch (state) {
    case ConvState.idle:
    case ConvState.listening:
      break;
    case ConvState.recording:
      _partialAsrText = '';
      _commandHandled = false;
      break;
    case ConvState.processing:
      // LLM 启动由 _processWithLlm 显式调用
      // VAD 由 Handler.processWithLlm 内部重启
      break;
    case ConvState.speaking:
      // 异步阈值更新在 _enterStateAsync 中
      break;
    case ConvState.confirmingBargeIn:
      _startBargeInDetection();  // 订阅是同步操作（见补充 1）
      break;
  }
}

void _exitStateSync(ConvState state) {
  switch (state) {
    case ConvState.idle:
    case ConvState.listening:
    case ConvState.recording:
      break;
    case ConvState.processing:
      _llmHandler.cancelLlmSubscription();
      _chatProvider?.cancelStreaming();
      break;
    case ConvState.speaking:
      // 不停 TTS。阈值恢复在 _exitStateAsync
      break;
    case ConvState.confirmingBargeIn:
      _cancelBargeInDetection();  // 取消订阅是同步操作
      break;
  }
}

// ============ 异步部分：fire-and-forget，不阻塞状态更新 ============

Future<void> _enterStateAsync(ConvState state) async {
  switch (state) {
    case ConvState.idle:
    case ConvState.processing:
    case ConvState.recording:
    case ConvState.confirmingBargeIn:
      break;
    case ConvState.listening:
      _startVadIfNotSuspended();
      break;
    case ConvState.speaking:
      await _vadAsrService.updateVadThresholdAsync(_vadThresholdDuringTts);
      _startVadIfNotSuspended();
      break;
  }
}

Future<void> _exitStateAsync(ConvState state) async {
  switch (state) {
    case ConvState.idle:
    case ConvState.listening:
    case ConvState.processing:
    case ConvState.confirmingBargeIn:
      break;
    case ConvState.recording:
      // 幂等守卫：_onVadSpeechEnd 和 _onAsrResult 废话回退都可能触发此路径
      if (_vadAsrService.isListening) {
        await _vadAsrService.stopListening();
      }
      break;
    case ConvState.speaking:
      await _vadAsrService.updateVadThresholdAsync(_vadThresholdNormal);
      break;
  }
}
```

### 3.2 关键设计决策

**Q1: 为什么拆成 Sync + Async？**

`_transitionTo` 从 stream listener 回调（同步上下文）中调用。如果 `await`
副作用才更新 `_state`，在 await 让出执行期间 VAD 新事件到达看到旧状态，可能触发
重复转换或非法路径。

方案：同步部分立即更新 `_state` 并清理，异步部分 fire-and-forget。

**Q2: `confirmingBargeIn → speaking` 时如何恢复 TTS？**

- `_enterState(speaking)` **不启动 TTS**，只管 VAD 阈值
- TTS 启动由事件处理方在 transition 之后显式调用
- `confirmingBargeIn → speaking`：噪音确认失败，TTS 本身没停过，无需操作
- `processing → speaking`：LLM 流完成，在 `_onLlmStreamComplete` 中显式启动 TTS
- `confirmingBargeIn → recording`：确认打断，在 transition 前显式停 TTS

**Q3: `recording → listening` 废话回退和 `recording → processing` 的 VAD 时序？**

- `_onVadSpeechEnd` 直接调 `_exitStateAsync(recording)` (fire-and-forget stopListening)，
  **不 transition**
- 保持在 `recording` 直到 ASR 结果到达：有效 → `_transitionTo(processing)`；废话 →
  `_transitionTo(listening)`
- `_onAsrResult` 内 transition 时 `_exitStateAsync(recording)` 会再次 stopListening（幂等）
- 这样避免了 "processing 但 LLM 未启动" 的空窗期

**Q4: `processing → listening` 思考打断时 VAD 是否重复启动？**

- `_exitStateSync(processing)` 取消 LLM 订阅（同步）
- `_enterStateAsync(listening)` 调 `_startVadIfNotSuspended()`
- 内部判断 `isListening`：若 VAD 已在运行则 `restartListening`（幂等）
- 与当前 `_handleThinkingBargeIn` 行为一致（当前也不停 VAD）

**Q5: `processing` 状态下 VAD 由谁启动？**

- `_enterStateSync(processing)` 不启动 VAD。`_exitStateAsync(recording)` 会
  `await stopListening()`（异步 fire-and-forget），VAD 停止
- VAD 重启由 `Handler.processWithLlm` 内部在 LLM 流创建后
  `await startVadListening()` 完成，用于思考打断检测
- 与当前代码 [L113](file:///d:/Repos/LLM/lib/providers/voice_chat/voice_chat_llm_handler.dart#L113) 行为一致

---

## 四、\_vadSuspended 隔离设计

### 4.1 语义

`_vadSuspended` 不是状态机维度，只是"当前状态下 VAD 是否暂停"的开关。
只影响 `_startVadIfNotSuspended()` 的行为，不参与 `_validTransitions` 校验。

### 4.2 使用场景

| 场景             | 操作           | 影响范围                                |
| ---------------- | -------------- | --------------------------------------- |
| 手动录音启动     | `suspendVad()` | recording 状态下 VAD 停止，ASR 继续转写 |
| 手动录音结束     | `resumeVad()`  | 回到 listening，重启 VAD                |
| 语音键盘启动     | `suspendVad()` | 任意非 idle 状态下暂停 VAD              |
| 语音键盘发送完成 | `resumeVad()`  | 恢复 VAD                                |

### 4.3 实现

```dart
bool _vadSuspended = false;

Future<void> suspendVad() async {
  if (_state == ConvState.idle || _vadSuspended) return;
  _vadSuspended = true;
  if (_vadAsrService.isListening) {
    await _vadAsrService.stopListening();
    _cancelVadSubscriptions();
  }
}

Future<void> resumeVad() async {
  if (!_vadSuspended) return;
  _vadSuspended = false;
  if (_state != ConvState.idle) {
    await _startVadIfNotSuspended();
  }
}

Future<void> _startVadIfNotSuspended() async {
  if (_vadSuspended) return;
  await _startVadListening();
}
```

---

## 五、\_commandHandled 的处理

### 5.1 当前问题

`_commandHandled` 在 `_onVadSpeechStart` 重置，但打断路径不经过 `_onVadSpeechStart`，
导致打断后首条 ASR 结果被丢弃。

### 5.2 新方案

- `_commandHandled` 绑定到 `recording` 状态的进入：`_enterState(recording)` 时重置为 `false`
- 这样无论是 VAD 触发的 `listening → recording` 还是打断触发的
  `confirmingBargeIn → recording`，都会重置
- `_commandHandled` 不再是全局隐式状态，而是 `recording` 状态内的局部标记
- transition 离开 `recording` 后 ASR 回调自然不会再被处理（`_state != recording`）

### 5.3 简化

进一步可考虑完全移除 `_commandHandled`：

- `_onAsrResult` 只在 `_state == recording` 时处理
- 一旦 transition 到 `processing`，后续 ASR 回调自动被忽略
- 但 ASR 回调可能比 transition 先到达（异步竞态），此时仍需去重
- **结论**：保留 `_commandHandled`，但生命周期绑定到 `recording` 状态

---

## 六、事件入口统一

### 6.1 VAD 事件

```dart
void _onVadSpeechStart() {
  switch (_state) {
    case ConvState.listening:
      _transitionTo(ConvState.recording);
      break;
    case ConvState.speaking:
      _transitionTo(ConvState.confirmingBargeIn);
      break;
    case ConvState.processing:
      // 思考打断：exitState(processing) 会 cancelLlm
      _transitionTo(ConvState.listening);
      break;
    default:
      // idle / recording / confirmingBargeIn 下忽略
      break;
  }
}

void _onVadSpeechEnd() {
  if (_state == ConvState.recording) {
    // VAD 检测到语音结束，只停 VAD（async），不 transition。
    // 保持在 recording 直到 ASR 结果到达再 transition。
    // 避免 "processing 但 LLM 未启动" 空窗期被 VAD 重入误触思考打断。
    // 注意：_exitStateSync(recording) 当前为空，如果未来需加同步逻辑，这里也要补上。
    _exitStateAsync(ConvState.recording);  // fire-and-forget stopListening
  }
}
```

### 6.2 ASR 结果

```dart
Future<void> _onAsrResult(String asrText) async {
  if (_state != ConvState.recording) return;
  if (_commandHandled) return;

  _memoryGenerationTimer?.cancel();

  final filterResult = _nonsenseFilter.filter(asrText);
  if (!filterResult.isValid) {
    // 废话 → 重启 VAD
    _transitionTo(ConvState.listening);
    return;
  }

  String textToSend = filterResult.filteredText;
  if (_inputMerger.hasPending) {
    textToSend = _inputMerger.merge(
      _inputMerger.pendingInputText, filterResult.filteredText);
    _inputMerger.clearPending();
    _chatProvider?.updateLastUserMessage(textToSend);
  }

  _partialAsrText = '';
  notifyListeners();

  // ... 命令解析、项目切换（同现有逻辑）
  // 有效文本 → 此时才 transition 到 processing
  _commandHandled = true;
  _transitionTo(ConvState.processing);
  _processWithLlm(textToSend);
}
```

### 6.3 打断二次确认

```dart
void _onBargeInConfirmed(bool confirmed) {
  if (_state != ConvState.confirmingBargeIn) return;
  if (confirmed) {
    if (_partialAsrText.trim().isNotEmpty) {
      _inputMerger.setPending(_partialAsrText.trim());
    }
    _ttsProvider?.stop();
    // LLM 流在上一个 speaking 状态前早已结束，cancel 为防御性清理
    _llmHandler.cancelLlmSubscription();
    _chatProvider?.cancelStreaming();
    _transitionTo(ConvState.recording);
  } else {
    // 噪音，TTS 没停过，继续播
    _transitionTo(ConvState.speaking);
  }
}
```

### 6.3（补充）BargeInDetection 订阅管理

`_enterStateSync(confirmingBargeIn)` 和 `_exitStateSync(confirmingBargeIn)`
依赖的底层实现，从当前 `_handleBargeIn()` 的逻辑提取：

```dart
void _startBargeInDetection() {
  _bargeInConfirmationSubscription?.cancel();
  _bargeInAudioSubscription?.cancel();
  _bargeInDetection.cancelDetection();

  _bargeInConfirmationSubscription =
      _bargeInDetection.confirmationStream.listen((confirmed) {
    _bargeInConfirmationSubscription?.cancel();
    _bargeInConfirmationSubscription = null;
    _bargeInAudioSubscription?.cancel();
    _bargeInAudioSubscription = null;
    _onBargeInConfirmed(confirmed);
  });

  bool detectionStarted = false;
  _bargeInAudioSubscription = _vadAsrService.audioChunkStream.listen((chunk) {
    if (!detectionStarted) {
      _bargeInDetection.startDetection(chunk);
      detectionStarted = true;
    } else {
      _bargeInDetection.feedAudioChunk(chunk);
    }
  });
}

void _cancelBargeInDetection() {
  _bargeInConfirmationSubscription?.cancel();
  _bargeInConfirmationSubscription = null;
  _bargeInAudioSubscription?.cancel();
  _bargeInAudioSubscription = null;
  _bargeInDetection.cancelDetection();
}
```

注意：`confirmingBargeIn` 期间 VAD 事件 **全部忽略**（见下面补充）。

### 6.3（补充）confirmingBargeIn 期间 VAD 行为

- `speaking → confirmingBargeIn` 时，`_exitStateAsync(speaking)` 将 VAD 阈值恢复为
  0.5（fire-and-forget），用户持续说的话可能触发 VAD speechStart/speechEnd 事件
- `_onVadSpeechStart` 对 `confirmingBargeIn` 走 `default: break;`（忽略）
- `_onVadSpeechEnd` 只判 `recording`，也忽略
- **只有 `BargeInDetectionService` 的确认结果驱动状态**：确认通过 →
  `_onBargeInConfirmed(true)` → `recording`；确认失败 →
  `_onBargeInConfirmed(false)` → `speaking`

### 6.4 LLM 流完成

```dart
Future<void> _onLlmStreamComplete() async {
  if (_state != ConvState.processing) return;

  final ttsContent = await _llmHandler.onLlmStreamComplete(
    scheduleMemoryGeneration: _scheduleMemoryGeneration,
  );

  _transitionTo(ConvState.speaking);
  if (ttsContent.isNotEmpty) {
    _ttsProvider?.speak(ttsContent).catchError((_) {
      onTtsPlaybackComplete();
    });
  }
  _scheduleMemoryGeneration();
}
```

详细时序见 [十一、VoiceChatLlmHandler 接口改造](#十一voicechatllmhandler-接口改造)。

### 6.5 TTS 播放完成

```dart
Future<void> onTtsPlaybackComplete() async {
  if (_state == ConvState.speaking) {
    _transitionTo(ConvState.listening);
  }
}
```

---

## 七、手动录音适配

### 7.1 startManualRecording

```dart
Future<bool> startManualRecording() async {
  if (_isManualRecording) return true;
  if (_state == ConvState.idle) return false;

  if (_state == ConvState.speaking || _state == ConvState.confirmingBargeIn) {
    // 断开 TTS 播放。confirmingBargeIn 时还需取消打断检测订阅
    // （_forceTransitionTo(recording) 的 exitState(confirmingBargeIn) 会调
    //   _cancelBargeInDetection，已涵盖）
    _ttsProvider?.stop();

    // 保留已转写文本供后续合并（与当前 _executeBargeIn 中的
    // _inputMerger.setPending 行为一致）
    if (_partialAsrText.trim().isNotEmpty) {
      _inputMerger.setPending(_partialAsrText.trim());
    }

    // LLM 流在 speaking/confirmingBargeIn 前已结束，cancel 为防御性清理
    _llmHandler.cancelLlmSubscription();
    _chatProvider?.cancelStreaming();
  }

  await suspendVad();

  _isManualRecording = true;
  await _forceTransitionTo(ConvState.recording);
  return true;
}
```

> **补充说明**：当前代码 `startManualRecording` 在 `speaking` 状态下调
> `_executeBargeIn()`，该方法除了停 TTS 外，还做了 `_inputMerger.setPending`
> + `cancelLlmSubscription` + `cancelStreaming` + 设 `_isBargeIn=true` +
> 转 `recording`。新方案中：
> - 停 TTS + 保留文本 + cancel LLM → 在 `startManualRecording` 中显式处理
> - 设 `_isBargeIn` → 由 `_forceTransitionTo(recording)` 的
>   `exitState(confirmingBargeIn)` 自动处理（`_isBargeIn` 不再存在）
> - 转 `recording` → 由 `_forceTransitionTo(recording)` 统一处理

### 7.2 stopManualRecording

```dart
Future<void> stopManualRecording() async {
  if (!_isManualRecording) return;
  _isManualRecording = false;
  await resumeVad();
  _transitionTo(ConvState.listening);
}
```

---

## 八、语音命令处理适配

### 8.1 \_resetToListening

当前 `_resetToListening` 重置 `_isBargeIn`、`_partialAsrText`，重启 VAD。
改造后简化为：

```dart
void _resetToListening() {
  _partialAsrText = '';
  _transitionTo(ConvState.listening);
}
```

`_isBargeIn` 已不存在，VAD 重启由 `_enterState(listening)` 处理。

### 8.2 \_handleResumeSpeaking

```dart
Future<void> _handleResumeSpeaking() async {
  // ... 同现有逻辑查找最后一条 assistant 消息
  _transitionTo(ConvState.speaking);
  _ttsProvider!.speak(ttsText).catchError((_) {
    onTtsPlaybackComplete();
  });
}
```

### 8.3 \_handleNewTopicIntent

```dart
Future<void> _handleNewTopicIntent() async {
  // 额外副作用：cancel LLM/TTS。
  // _forceTransitionTo(idle) 的 exitState 也会 cancel（见下说明），但显式更安全。
  _llmHandler.cancelLlmSubscription();
  _chatProvider?.cancelStreaming();
  _ttsProvider?.stop();

  await _forceTransitionTo(ConvState.idle);

  await _projectHandler.handleNewTopic(_chatProvider);

  // 守卫：handleNewTopic 期间用户可能退出对话模式（如蓝牙断连触发
  // exitConversationMode），此时 _state 已为 idle，不应再转 listening
  if (_state == ConvState.idle) return;

  _ttsProvider?.speak('话题已创建').catchError((_) {});
  await Future.delayed(const Duration(seconds: 2));

  // 二次守卫：delay 期间同样可能退出
  if (_state != ConvState.idle) {
    _transitionTo(ConvState.listening);
  }
}
```

> **补充说明**：
>
> 1. **exitState 覆盖范围**：`_forceTransitionTo(idle)` 的
>    `_exitStateSync(processing)` 会 `cancelLlmSubscription` + `cancelStreaming`，
>    `_exitStateSync(speaking)` 不停 TTS（TTS 由本方法显式停），
>    `_exitStateSync(confirmingBargeIn)` 会 `_cancelBargeInDetection`。
>    因此显式的三行 cancel 中，`cancelLlmSubscription` + `cancelStreaming` 对
>    `processing` 状态与 exitState 重复，对 `speaking`/`confirmingBargeIn` 状态
>    是必要的（这两个状态的 exitStateSync 不做 LLM cancel）。保留显式调用是
>    防御性编程，对所有可能的前状态都安全。
>
> 2. **状态守卫**：当前代码（第603行）用 `if (_mode != ConversationMode.idle)`
>    守卫 `_transitionTo(listening)`，方案改为两次守卫——`handleNewTopic` 后和
>    `Future.delayed` 后各一次——防止异步期间用户退出导致非法转换
>    `idle → listening`。

---

## 九、ConversationMode 兼容层

UI 层当前消费 `ConversationMode` 枚举（idle/listening/recording/processing/speaking）。
新增的 `confirmingBargeIn` 没有对应的 UI 映射。

### 9.1 方案：保留 ConversationMode 作为 UI 映射

```dart
// 保留原有枚举，供 UI 层消费
enum ConversationMode {
  idle,
  listening,
  recording,
  processing,
  speaking,
}

// 新增内部状态枚举
enum ConvState {
  idle,
  listening,
  recording,
  processing,
  speaking,
  confirmingBargeIn,
}
```

### 9.2 映射关系

```dart
ConversationMode get mode {
  switch (_state) {
    case ConvState.confirmingBargeIn:
      return ConversationMode.speaking;  // UI 仍显示为"回复中"
    default:
      return ConversationMode.values[_state.index];
  }
}
```

这样 UI 层零改动，`confirmingBargeIn` 对 UI 透明。

---

## 十、改造后的字段对比

| 改造前                      | 改造后               | 说明                                            |
| --------------------------- | -------------------- | ----------------------------------------------- |
| `_mode` (ConversationMode)  | `_state` (ConvState) | 新增 confirmingBargeIn                          |
| `_isBargeIn`                | ❌ 删除              | 由 `_state == confirmingBargeIn` 替代           |
| `_isManualRecording`        | 保留                 | 作为 `_vadSuspended` 的使用方标记，不参与状态机 |
| `_isVdaPaused`              | `_vadSuspended`      | 重命名，语义更清晰                              |
| `_commandHandled`           | 保留                 | 生命周期绑定到 recording 状态进入时重置         |
| `_partialAsrText`           | 保留                 | 无变化                                          |
| `_pendingSwitchProjectText` | 保留                 | 无变化；1.1 中列为隐式状态维度，改造后生命周期不变 |
| `_statusText`               | 保留                 | `_transitionTo` 自动根据目标状态设置默认值      |

---

## 十一、VoiceChatLlmHandler 接口改造

### 11.1 当前问题

Handler 内部有 **5 处**通过回调驱动 Orchestrator 状态：

| 位置           | 场景                    | 当前做法                                                                               |
| -------------- | ----------------------- | -------------------------------------------------------------------------------------- |
| 空文本回退     | userText.trim().isEmpty | `onModeChanged(listening)` + `startVadListening()`                                     |
| 无聊天对象回退 | currentChat == null     | `onModeChanged(listening)` + `startVadListening()`                                     |
| 进入处理       | 准备发起 LLM 流         | `onModeChanged(processing)`                                                            |
| LLM 流错误     | stream.onError          | `onModeChanged(listening)` + `startVadListening()`                                     |
| LLM 请求失败   | try/catch               | `onModeChanged(listening)` + `startVadListening()`                                     |
| 流完成         | stream.onDone           | `onLlmStreamComplete()` → 再回调链 → `onModeChanged(speaking)` + `startVadListening()` |

方案 Step 7 说"移除 `onModeChanged`"，但没定义替代方案。需要统一成一个明确的接口。

### 11.2 新接口设计

Handler 只暴露一个状态通知回调，不自己管 VAD：

```dart
class VoiceChatLlmHandler {
  // ...

  /// 状态变化通知。Handler 不直接操作 Orchestrator 状态，
  /// 而是通知 Orchestrator 应该转换到哪个状态。
  /// Orchestrator 的 _enterState / _exitState 负责 VAD/TTS 的副作用。
  void Function(ConvState nextState)? onStateChange;

  // ...
}
```

所有回退路径统一为：

```dart
onStateChange?.call(ConvState.listening);
```

VAD 重启由 Orchestrator 的 `_enterState(listening)` 处理。

### 11.3 改造后的 Handler 方法签名

**processWithLlm 签名简化**：

```dart
Future<void> processWithLlm({
  required String userText,
  required Future<void> Function() startVadListening,  // 保留：LLM流创建后重启VAD
  required void Function() onLlmStreamComplete,         // 保留：流完成通知
}) async {
  if (userText.trim().isEmpty) {
    onStateChange?.call(ConvState.listening);
    return;
  }

  // 防御性清理：处理重复调用边界（如上一次 LLM 流未正常结束又触发新请求）
  // _exitStateSync(processing) 也会 cancelLlmSubscription + cancelStreaming，
  // 但 Handler 不依赖 Orchestrator 的 exitState 时序，此处显式清理更安全。
  // _ttsProvider?.stop() 仅在 Orchestrator 侧处理（Handler 不持有 TTS 状态）。
  cancelLlmSubscription();
  _chatProvider?.cancelStreaming();

  // ...
  if (chatProvider.currentChat == null) {
    onStateChange?.call(ConvState.listening);
    return;
  }

  // ... 发起 LLM 流
  // onModeChanged(ConvState.processing) 删除 ——
  //   由 Orchestrator 在调用 _processWithLlm 前先 _transitionTo(processing)

  final stream = repo.chatStream(...);
  chatProvider.state = ChatState.streaming;
  chatProvider.notify();

  // 关键保留：LLM 流创建后重启 VAD（用于思考打断检测）
  await startVadListening();

  _llmSubscription = stream.listen(
    (token) { /* 不变 */ },
    onDone: () {
      chatProvider.cancelTypingAnimation();
      if (chatProvider.hasBufferedContent) {
        chatProvider.flushBuffers();
      }
      onLlmStreamComplete();
    },
    onError: (e) {
      chatProvider.cancelStreaming();
      onStateChange?.call(ConvState.listening);
    },
  );
  // ...
  } catch (e) {
    onStateChange?.call(ConvState.listening);
  }
}
```

**onLlmStreamComplete 签名简化**：

当前 `onLlmStreamComplete` 通过 `onModeChanged(speaking)` + `startVadListening` 回调
驱动状态。改造后这些由 Orchestrator 处理，Handler 只负责保存消息和 ChatProvider 清理。

**关键**：Handler 必须在清空 `currentStreamingContent` 之前把 TTS 文本返回给 Orchestrator，
否则 Orchestrator 读到的永远是空串。

```dart
/// 返回 TTS 需要播放的文本（已过滤 reasoning），供 Orchestrator 启动 TTS
Future<String> onLlmStreamComplete({
  required void Function() scheduleMemoryGeneration,
}) async {
  final chatProvider = _chatProvider;
  final contentForTts = chatProvider?.currentStreamingContent ?? '';
  final reasoning = chatProvider?.currentStreamingReasoning ?? '';

  // 在清空前截取 TTS 文本
  final filtered = TtsTextFilter.filterForTts(contentForTts);

  chatProvider?.flushStreamingTtsRemainder();
  chatProvider?.currentStreamingContent = '';
  chatProvider?.currentStreamingReasoning = '';
  chatProvider?.state = ChatState.idle;
  chatProvider?.notify();

  // 保存消息（纯数据操作，不涉及状态转换）
  if (chatProvider != null && (contentForTts.isNotEmpty || reasoning.isNotEmpty)) {
    final fullContent = reasoning.isNotEmpty
        ? '${AppConfig.thinkTag}$reasoning${AppConfig.thinkEndTag}\n\n$contentForTts'
        : contentForTts;
    await _saveAssistantMessage(chatProvider, fullContent);
    await chatProvider.loadMessages();
  }

  return filtered;
}
```

注意：**TTS 启动、VAD 阈值调整、VAD 重启由 Orchestrator.\_onLlmStreamComplete 处理**。

### 11.4 Orchestrator 侧调用方式

```dart
void _processWithLlm(String userText) {
  // _onAsrResult 已经 transitionTo(processing)，此处 _state 已是 processing
  // _transitionTo 内部 _state == next 判断使其成为无害 no-op
  _transitionTo(ConvState.processing);

  _llmHandler.processWithLlm(
    userText: userText,
    startVadListening: _startVadListening,
    onLlmStreamComplete: _onLlmStreamComplete,
  );
}

Future<void> _onLlmStreamComplete() async {
  if (_state != ConvState.processing) return;

  // Handler 保存消息并返回 TTS 文本（在清空 currentStreamingContent 前截取）
  final ttsContent = await _llmHandler.onLlmStreamComplete(
    scheduleMemoryGeneration: _scheduleMemoryGeneration,
  );

  _transitionTo(ConvState.speaking);
  if (ttsContent.isNotEmpty) {
    _ttsProvider?.speak(ttsContent).catchError((_) {
      onTtsPlaybackComplete();
    });
  }
  _scheduleMemoryGeneration();
}
```

### 11.5 Orchestrator 内的 \_transitionTo / \_forceTransitionTo 实现

```dart
void _transitionTo(ConvState next, {String? statusText}) {
  if (_state == next) return;
  _assertValidTransition(_state, next);

  // 1. 同步：立即更新 _state，清理订阅，重置字段
  final prev = _state;
  _exitStateSync(prev);
  _state = next;
  _enterStateSync(next);

  _statusText = statusText ?? _defaultStatusText(_state);
  notifyListeners();

  // 2. 异步：fire-and-forget（VAD 启停、阈值调整等）
  _exitStateAsync(prev);
  _enterStateAsync(next);
}

Future<void> _forceTransitionTo(ConvState next) async {
  if (_state == next) return;
  // 跳过 _validTransitions 校验，但保留 enter/exit 副作用
  final prev = _state;
  _exitStateSync(prev);
  _state = next;
  _enterStateSync(next);
  await _exitStateAsync(prev);
  await _enterStateAsync(next);

  _statusText = _defaultStatusText(_state);
  notifyListeners();
}

String _defaultStatusText(ConvState state) {
  switch (state) {
    case ConvState.idle:              return '';
    case ConvState.listening:         return '对话模式：监听中...';
    case ConvState.recording:         return '对话模式：录音中...';
    case ConvState.processing:        return '对话模式：AI 思考中...';
    case ConvState.speaking:          return '对话模式：AI 回复中...';
    case ConvState.confirmingBargeIn: return '对话模式：确认打断中...';
  }
}
```

`_forceTransitionTo` 仅用于 `startManualRecording` 和 `_handleNewTopicIntent` 等
用户显式操作。调用方只需处理 enter/exit 未涵盖的额外副作用（如手动录音的停 TTS、
新话题的取消已结束的 LLM 流）。

### 11.6 Handler 绑定时的回调注入

```dart
// 在 VoiceChatOrchestrator.bindProviders 中：
_llmHandler.onStateChange = (nextState) {
  _transitionTo(nextState);
};
```

---

## 十二、分步改造计划

### Step 1：新增 ConvState 枚举和 \_validTransitions

- 文件：`voice_chat_orchestrator.dart`
- 新增 `ConvState` 枚举
- 新增 `_validTransitions` 常量和 `_assertValidTransition` 方法
- 新增 `_transitionTo` / `_forceTransitionTo` 方法
- 新增 `_defaultStatusText` 映射

### Step 2：实现 \_enterState / \_exitState（Sync + Async 拆分）

- 从当前散落的 VAD/LLM/TTS 启停逻辑中提取
- **Sync 部分**：`_exitStateSync`（cancel 订阅、清理字段）、`_enterStateSync`（重置字段、启动噪音检测订阅）
- **Async 部分**：`_exitStateAsync`（VAD 停止、阈值恢复）、`_enterStateAsync`（VAD 启动、阈值调整）
- 注意 `_enterStateAsync(speaking)` 要先 `await` 阈值更新再启 VAD

### Step 3：重写事件入口

- `_onVadSpeechStart` → switch 分支（`_transitionTo` 为同步方法，安全）
- `_onVadSpeechEnd` → 只停 VAD（`_exitStateAsync` fire-and-forget），不 transition
- `_onAsrResult` → 有效结果时 `_transitionTo(processing)` + `_processWithLlm`；废话时 `_transitionTo(listening)`
- `_onBargeInConfirmed` → 新方法（替代 `_handleBargeIn` + `_executeBargeIn`）
- `onTtsPlaybackComplete` → 简化

### Step 4：删除旧 flag

- 删除 `_isBargeIn`
- 重命名 `_isVdaPaused` → `_vadSuspended`
- 实现 `suspendVad()` / `resumeVad()`
- 实现 `_startBargeInDetection()` / `_cancelBargeInDetection()`（见 6.3 补充）

### Step 5：适配手动录音 / 语音键盘

- `startManualRecording` / `stopManualRecording` 用 `_forceTransitionTo`（保留 enter/exit）
- 调用方只需额外处理停 TTS
- `pauseVdaForVoiceKeyboard` → `suspendVad()`
- `resumeVdaForVoiceKeyboard` → `resumeVad()`

### Step 6：ConversationMode 兼容层

- `mode` getter 做映射
- `statusText` 根据 `_state` 自动生成默认值

### Step 7：VoiceChatLlmHandler 适配

- 新增 `onStateChange` 回调属性（`void Function(ConvState)?`）
- `processWithLlm` 签名：移除 `onModeChanged` 参数；保留 `startVadListening` 和 `onLlmStreamComplete`
- `processWithLlm` 内部：5 处回退替换为 `onStateChange?.call(ConvState.listening)`
- `onLlmStreamComplete` 签名：返回 `Future<String>`（TTS 文本），移除状态相关参数
- `onLlmStreamComplete` 内部：在清空 `currentStreamingContent` **前**截取并返回 TTS 文本
- Orchestrator.\_onLlmStreamComplete：接收 Handler 返回值作为 TTS 文本
- Orchestrator.\_processWithLlm：先 `_transitionTo(processing)`，再调 Handler
- bindProviders 中注入 `_llmHandler.onStateChange`

### Step 8：测试

- 单元测试覆盖所有合法转换路径
- 单元测试覆盖非法转换（assert 断言）
- 单元测试覆盖 enter/exit 副作用
- 手动测试：正常对话流程、打断、思考打断、手动录音、语音键盘

---

## 十三、风险点

| 风险                                                   | 缓解措施                                                                                          |
| ------------------------------------------------------ | ------------------------------------------------------------------------------------------------- |
| `_transitionTo` 中间态被重入                           | Sync 部分立即更新 `_state`，Async 部分 fire-and-forget                                            |
| `_onLlmStreamComplete` 读空 `currentStreamingContent`  | Handler 在清空前截取 TTS 文本，通过返回值传递                                                     |
| `_forceTransitionTo` 跳过 enter/exit                   | 改为保留 enter/exit，只跳过 `_validTransitions` 校验                                              |
| `speechEnd → processing` 空窗期 VAD 重入               | speechEnd 只停 VAD 不 transition，保持 recording 直到 ASR 结果                                    |
| `_onAsrResult` 守卫丢弃 processing 状态下的 ASR 结果   | recording→processing 的 transition 发生在 ASR 结果处理中，守卫 `_state != recording` 正确         |
| `startManualRecording` 重入守卫缺失                    | 添加 `if (_isManualRecording) return true` + `_isManualRecording = true`                          |
| 手动录音 `_forceTransitionTo` 绕过校验                 | 仅限用户显式操作，code review 确认                                                                |
| `_onBargeInConfirmed(false)` 回到 speaking 时 TTS 状态 | TTS 没停过，无需恢复；若 TTS 自然播完，`onTtsPlaybackComplete` 会被 ignoring 在 confirmingBargeIn |
| ASR 回调与 transition 的异步竞态                       | `_commandHandled` + `_state` 双重守卫                                                             |
| `_exitStateAsync(recording)` 重复调用                   | 加 `isListening` 幂等守卫，确保多次调用安全                                                       |
| `_onVadSpeechEnd` 绕过 `_exitStateSync`                | 当前 `_exitStateSync(recording)` 为空无影响；已加注释，未来加同步逻辑时需同步补上                   |
| `_enterStateAsync(speaking)` VAD 先于阈值更新启动      | `await updateVadThresholdAsync` 再 `_startVadIfNotSuspended`                                      |
| Handler 回退路径缺少 VAD 重启                          | 统一用 `onStateChange` 通知 Orchestrator，由 `_enterStateAsync(listening)` 处理                   |
| confirmingBargeIn 期间 VAD 事件干扰                    | `_onVadSpeechStart` 对 confirmingBargeIn 忽略，`_onVadSpeechEnd` 只判 recording                   |
