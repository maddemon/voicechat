# 语音输入重构方案 — 底部电话入口 + 统一录音指示条

## 1. 背景与目标

### 1.1 当前问题

1. **麦克风切换模式多余**：底部输入框默认即可打字+长按录音，但左侧还有麦克风图标（`Icons.mic_outlined`），点击后切换到纯"按住说话"模式（`VoiceButton` 占据整个输入区），这个切换毫无必要
2. **AppBar 对话模式图标位置不佳**：VAD 对话模式入口在 AppBar 顶部，大屏手机单手操作不便
3. **AppBar 图标状态简陋**：仅4色静态跳变（绿/蓝/橙/紫），idle 时隐藏，用户难以感知状态
4. **录音遮罩遮挡输入框**：`VoiceRecordingOverlay` 高 220dp 全遮挡，用户录音时无法看到输入框
5. **VAD 录音无视觉反馈**：VAD 对话模式检测到语音时，只有 `BluetoothRecordingBanner` 横幅变色，无波形/振幅反馈

### 1.2 目标

```
┌─────────────────────────────────────┐
│ AppBar   [模型名]                   │  ← 移除对话模式图标
├─────────────────────────────────────┤
│                                     │
│          聊天消息区域                │
│                                     │
├─────────────────────────────────────┤
│ 〰〰〰〰〰〰〰〰〰〰〰〰〰〰〰〰〰〰  │  ← 波形独占整行，绿色
│       松开发送，上滑取消            │  ← 提示词居中，小字
│ [📞] [文字输入框]        [发送]     │  ← 📞替代mic，点击开/关VAD
└─────────────────────────────────────┘
```

- **移除**：麦克风图标、语音/文字模式切换（`_isVoiceMode`）、`VoiceButton` 组件
- **替代**：底部左侧放电话图标（`Icons.phone_in_talk`），点击开启/关闭 VAD 对话模式
- **移除**：AppBar 对话模式图标
- **改造**：`VoiceRecordingOverlay`（220dp 全遮挡遮罩）→ 统一录音指示条（窄条，不遮挡输入框）
- **移除**：`BluetoothRecordingBanner` 横幅（指示条替代）
- **保留**：长按录音（默认行为不变）

---

## 2. 统一录音指示条设计

### 2.1 组件形态

- **宽度**：占满屏幕宽度
- **高度**：36-40dp
- **布局**：波形独占整行（24-28dp），提示词在波形下方居中（10-12sp）
- **位置**：紧贴输入框上方，**不遮挡输入框**
- **动画**：`SlideTransition` 从下方滑入/滑出

### 2.2 状态与视觉映射

| 场景               | 波形颜色 | 提示词               | 振幅源                                                   | 结束行为           |
| ------------------ | -------- | -------------------- | -------------------------------------------------------- | ------------------ |
| 长按录音           | 绿色     | "松开发送，上滑取消" | `RecordingProvider.amplitudeNotifier`                    | 松开→隐藏并发送    |
| 长按上滑取消       | **红色** | "已取消"             | —                                                        | 1.2s 后隐藏        |
| VAD 检测到语音     | 绿色     | "录音中"             | `SherpaOnnxVadAsrService` PCM 振幅（`audioChunkStream`） | VAD speechEnd→隐藏 |
| VAD 识别到无效语音 | **红色** | "识别到无效语音"     | —                                                        | 1.2s 后隐藏        |

### 2.3 颜色过渡

- 绿色↔红色用 `AnimatedContainer` + `Color.lerp` 渐变，不跳变
- 透明度随振幅变化：`0.4 + normalizedAmplitude * 0.6`

### 2.4 波形绘制

使用 `CustomPainter` 绘制连续波形曲线（非柱状条），视觉更流畅：

```
         ╱╲     ╱╲
───────╱──╲──╱──╲──────
      ╲  ╱╲╱  ╱
       ╲╱    ╲╱
```

- 输入：振幅值（0.0~1.0），来自统一的 `ValueNotifier<double>`
- 波形由多段正弦叠加 + 振幅驱动
- 红色状态时波形逐渐衰减至静止后隐藏

### 2.5 振幅数据源统一

当前两套振幅源：

- 长按录音：`RecordingProvider.amplitudeNotifier`（`ValueNotifier<double>`）
- VAD 录音：`SherpaOnnxVadAsrService` 的 PCM 音频流（`audioChunkStream`，类型 `Stream<Float32List>`）

**统一接口**：新建 `AmplitudeBridge`，向指示条暴露单一 `ValueNotifier<double>`：

```dart
class AmplitudeBridge {
  final ValueNotifier<double> amplitude = ValueNotifier<double>(0.0);

  void connectRecordingProvider(RecordingProvider provider) {
    _subscription = provider.amplitudeNotifier.addListener(() {
      amplitude.value = provider.amplitudeNotifier.value;
    });
  }

  void connectVadAsrService(SherpaOnnxVadAsrService service) {
    // 订阅 service 的 audioChunkStream，计算 RMS 振幅
    _vadSub = service.audioChunkStream.listen((pcmData) {
      final rms = sqrt(pcmData.map((s) => s * s).reduce((a, b) => a + b) / pcmData.length);
      amplitude.value = (rms * 5.0).clamp(0.0, 1.0); // 归一化
    });
  }

  void disconnect() {
    _subscription?.cancel();
    _vadSub?.cancel();
    amplitude.value = 0.0;
  }
}
```

**注意**：VAD 振幅源依赖 `audioChunkStream` 的 emit 频率。当前 `SherpaOnnxVadAsrService` 在 recording 阶段会持续输出 PCM 数据，emit 间隔约 50-100ms，可满足波形刷新需求。

### 2.6 指示条状态管理（❗ Review 补充）

`RecordingIndicatorBar` 的状态（hidden/recording/cancelling/invalidSpeech）由 **两个源** 驱动：

| 源                                         | 触发时机                  | 对应状态        |
| ------------------------------------------ | ------------------------- | --------------- |
| `RecordingProvider` 长按开始               | `isRecordingUI = true`    | `recording`     |
| `RecordingProvider` 上滑取消               | `isCancelling = true`     | `cancelling`    |
| `RecordingProvider` 松开/取消              | `isRecordingUI = false`   | `hidden`        |
| `VoiceChatOrchestrator` VAD speechStart    | 通过现有 `vadEventStream` | `recording`     |
| `VoiceChatOrchestrator` 无效 ASR           | 新增 `onInvalidSpeech`    | `invalidSpeech` |
| `VoiceChatOrchestrator` VAD speechEnd/隐藏 | orchestrator 状态切换     | `hidden`        |

**方案**：`ChatComposer` 作为状态路由中心，同时监听 `RecordingProvider` 和 `VoiceChatOrchestrator`，将两者的事件统一映射为 `RecordingIndicatorState` 传给指示条。不引入额外的 Provider。

---

## 3. 底部电话图标设计

### 3.1 位置与布局

替换 `_buildTextPlaceholder` 中 `Icons.mic_outlined` 的位置（`voice_composer.dart:244-248`），同时替换 `TextInputWidget._buildNormal` 中的相同图标（❗ Review 补充——原方案遗漏了激活态输入框中的图标）：

```
原来：[mic_icon] [输入框/hint]        [plus_icon]
改为：[phone_icon] [输入框/hint/TextField] [send/plus_icon]
```

### 3.2 状态视觉

| ConversationMode | 图标颜色                               | 动画                         | 点击行为          |
| ---------------- | -------------------------------------- | ---------------------------- | ----------------- |
| `idle`           | `colorScheme.onSurfaceVariant`（灰色） | 无                           | 进入 VAD 对话模式 |
| `listening`      | `Colors.blue`                          | 呼吸脉动（缩放 1.0↔1.15）    | 退出对话模式      |
| `recording`      | `Colors.green`                         | 声波涟漪（多层环形扩散）     | 退出对话模式      |
| `processing`     | `Colors.orange`                        | 微旋转（RotationTransition） | 退出对话模式      |
| `speaking`       | `Colors.purple`                        | 呼吸脉动                     | 退出对话模式      |

### 3.3 动画实现

**呼吸脉动**：`AnimationController(duration: 1200ms, repeat)` + `ScaleTransition(begin: 1.0, end: 1.15)` + `Curves.easeInOut`

**声波涟漪**：`AnimationController(duration: 800ms, repeat)` + 多层 `CustomPainter` 环形，半径随时间扩散，透明度递减，振幅驱动环数

**颜色渐变**：`AnimatedContainer` 或 `TweenAnimationBuilder<Color>` 驱动图标颜色，不跳变

---

## 4. 详细代码变更

### 4.1 移除语音/文字模式切换

**文件**：`lib/widgets/voice_composer.dart`

| 变更                                                       | 说明                                          |
| ---------------------------------------------------------- | --------------------------------------------- |
| 删除字段 `_isVoiceMode`                                    | 不再有语音/文字模式概念                       |
| 删除方法 `_toggleInputMode()`                              | 不再需要切换                                  |
| 删除 `Stack` + `Opacity` + `IgnorePointer` 三层叠放        | 只保留文字输入一层                            |
| 删除 `VoiceButton` 层级                                    | 不再显示"按住说话"按钮                        |
| `_buildTextPlaceholder` 中 `Icons.mic_outlined` → 电话图标 | 见 4.2                                        |
| `initialVoiceMode` 参数删除                                | 不再需要                                      |
| `_handleSubmitted` 中删除 `_isVoiceMode = true`            | 发送后不切回语音模式                          |
| `_onKeyboardClosed` 中 `!_isVoiceMode` 条件简化            | 只需判断 `_isTextFieldActive`                 |
| `build()` 中长按手势条件改为 `!_isTextFieldActive`         | 仅在 placeholder 态绑手势，避免与文本选择冲突 |

### 4.2 底部电话图标 + 移除停止按钮

**新建文件**：`lib/widgets/voice_composer/conversation_mode_icon.dart`

组件 `ConversationModeIcon`：

- 使用 `Icons.phone_in_talk` 图标
- 监听 `VoiceChatOrchestrator.mode`
- 根据 `ConversationMode` 渲染不同动画状态
- 点击调用 `orchestrator.toggleConversationMode()`
- idle 态常驻显示灰色图标（非隐藏）

**修改文件**：

1. `lib/widgets/voice_composer.dart` — `_buildTextPlaceholder` 中替换
2. `lib/widgets/voice_composer/text_input.dart` — `_buildNormal` 中替换（❗ Review 补充）

```dart
// 原来（两处）
IconButton(
  icon: const Icon(Icons.mic_outlined),
  onPressed: _toggleInputMode,
  tooltip: '切换到语音输入',
)

// 改为
ConversationModeIcon()
```

**同时修改 `text_input.dart`**：

- 移除 `onStop` 回调参数和 `Icons.stop_circle` 按钮
- `showSend` 改为仅依赖 `hasText`（不再依赖 `isStreaming`）
- 始终只显示发送图标（`Icons.arrow_circle_up_outlined`），不再显示停止图标
- VAD 模式下 Orchestrator 自己管理打断/停止，输入框的停止按钮无用且造成困惑

### 4.3 移除 AppBar 对话模式图标

**文件**：`lib/screens/chat/chat_app_bar.dart`

- 删除 `_buildBluetoothIcon` 方法（第 178-212 行）
- 删除 AppBar actions 中对该方法的调用

### 4.4 移除 BluetoothRecordingBanner

**文件**：

- 删除 `lib/widgets/bluetooth_recording_banner.dart`
- **无需**在 `chat_screen.dart` 移除引用（该文件未被任何 dart 文件 import，❗ Review 补充）

### 4.5 VoiceRecordingOverlay → 统一录音指示条

**删除文件**：`lib/widgets/voice_recording_overlay.dart`

**新建文件**：`lib/widgets/recording_indicator_bar.dart`

组件 `RecordingIndicatorBar`：

```dart
class RecordingIndicatorBar extends StatefulWidget {
  final ValueNotifier<double> amplitudeNotifier;
  final RecordingIndicatorState state;
  final String? hint;

  const RecordingIndicatorBar({
    super.key,
    required this.amplitudeNotifier,
    required this.state,
    this.hint,
  });
}

enum RecordingIndicatorState {
  hidden,       // 隐藏
  recording,    // 绿色波形 + 提示
  cancelling,   // 红色 + "已取消"
  invalidSpeech, // 红色 + "识别到无效语音"
}
```

特性：

- 高度 36dp，宽度占满
- 布局：Column - 波形（24dp，CustomPainter 正弦叠加）+ 提示词（10sp，居中）
- `SlideTransition` 从下方滑入（200ms easeOutCubic），滑出（150ms easeInCubic）
- `cancelling` / `invalidSpeech` 状态 1.2s 后自动切为 `hidden`
- 状态由外部传入，内部用 `AnimationController` 做唯一动画控制（避免定时器与外部状态双重控制冲突，❗ Review 补充）

**修改文件**：`lib/screens/chat/chat_composer.dart`

- 替换 `Positioned` 中的 `VoiceRecordingOverlay` 为 `RecordingIndicatorBar`
- `RecordingIndicatorBar` 放在 `VoiceComposer` **上方**而非 `Stack` 叠加
- 用 `Column` 布局：`[RecordingIndicatorBar, VoiceComposer]`
- `ChatComposer` 作为状态路由中心，同时监听 `RecordingProvider` 和 `VoiceChatOrchestrator`

### 4.6 振幅桥接

**新建文件**：`lib/providers/amplitude_bridge.dart`

- 统一长按录音和 VAD 录音的振幅数据源
- 暴露单一 `ValueNotifier<double>` 给 `RecordingIndicatorBar`
- 由 `ChatComposer` 管理生命周期
- VAD 振幅从 `SherpaOnnxVadAsrService.audioChunkStream`（`Stream<Float32List>`）计算 RMS 获取

### 4.7 VAD 无效语音反馈

**文件**：`lib/providers/voice_chat_orchestrator.dart`

当前 `_onAsrResult()`（第 383-435 行）已有无意义文本过滤逻辑。需要：

- 当识别结果被判为无效时，发送状态通知
- 新增 `InvalidSpeechNotifier`（`ChangeNotifier`），在 `_onAsrResult` 无效分支中触发
- `ChatComposer` 监听此通知，将指示条切为 `invalidSpeech` 状态，1.2s 后自动隐藏

### 4.8 长按录音手势保留

**文件**：`lib/widgets/voice_composer.dart`

- 保留 `RecordingGestureController` 和 `RawGestureDetector` 包裹
- 长按手势仅在 **placeholder 态（`!_isTextFieldActive`）** 时绑定（❗ Review 修正——不与 TextField 文本选择冲突）
- `onVoiceStart` / `onVoiceEnd` 回调保留，但不再与 `_isVoiceMode` 关联
- 长按开始 → `RecordingProvider.isRecordingUI = true` → `ChatComposer` 将指示条切为 `recording`
- 长按上滑取消 → `RecordingProvider.isCancelling = true` → 指示条切为 `cancelling`
- 长按松开 → 发送 + 指示条隐藏

### 4.9 InputModeProvider 简化

**文件**：`lib/providers/input_mode_provider.dart` + `lib/injection.dart`

- 移除 `InputModeProvider`（整个文件和所有引用）
- VAD 对话模式的状态由 `VoiceChatOrchestrator` 管理，不再需要单独的输入模式状态
- `injection.dart` 中移除注册和 Provider 注入（❗ Review 补充——原方案遗漏）

---

## 5. 文件变更清单

| 操作     | 文件路径                                                 | 说明                                                                                               |
| -------- | -------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| **修改** | `lib/widgets/voice_composer.dart`                        | 移除 `_isVoiceMode`、三层叠放、麦克风图标；添加电话图标、保留长按手势                              |
| **删除** | `lib/widgets/voice_composer/voice_button.dart`           | "按住说话"按钮组件，不再需要                                                                       |
| **修改** | `lib/widgets/voice_composer/text_input.dart`             | 移除 `onToggleInputMode`、`onStop`/停止按钮，`showSend` 改为仅依赖 `hasText`，麦克风替换为电话图标 |
| **新建** | `lib/widgets/voice_composer/conversation_mode_icon.dart` | 电话图标 + 状态动画                                                                                |
| **删除** | `lib/widgets/voice_recording_overlay.dart`               | 220dp 全遮挡遮罩                                                                                   |
| **新建** | `lib/widgets/recording_indicator_bar.dart`               | 统一录音指示条                                                                                     |
| **新建** | `lib/providers/amplitude_bridge.dart`                    | 振幅数据源统一桥接                                                                                 |
| **修改** | `lib/screens/chat/chat_composer.dart`                    | 替换 Overlay 为指示条，Column 布局，状态路由                                                       |
| **修改** | `lib/screens/chat/chat_app_bar.dart`                     | 移除 `_buildBluetoothIcon`                                                                         |
| **删除** | `lib/widgets/bluetooth_recording_banner.dart`            | 横幅由指示条替代                                                                                   |
| **修改** | `lib/screens/chat_screen.dart`                           | 接入指示条状态、接入无效语音监听                                                                   |
| **修改** | `lib/providers/voice_chat_orchestrator.dart`             | 新增无效语音通知                                                                                   |
| **删除** | `lib/providers/input_mode_provider.dart`                 | 不再需要，VAD 状态由 Orchestrator 管理                                                             |
| **修改** | `lib/injection.dart`                                     | 移除 InputModeProvider 注册和注入                                                                  |

---

## 6. 实施步骤

| 步骤 | 任务                                                                                          | 依赖       |
| ---- | --------------------------------------------------------------------------------------------- | ---------- |
| 1    | 新建 `AmplitudeBridge`                                                                        | 无         |
| 2    | 新建 `ConversationModeIcon`（电话图标+动画）                                                  | 无         |
| 3    | 修改 `voice_composer.dart`：移除 `_isVoiceMode`，替换麦克风图标为电话图标，简化为单层文字输入 | 步骤 2     |
| 4    | 删除 `voice_button.dart`                                                                      | 步骤 3     |
| 5    | 修改 `text_input.dart`：移除 `onToggleInputMode`，替换麦克风为电话图标                        | 步骤 3     |
| 6    | 新建 `RecordingIndicatorBar`                                                                  | 步骤 1     |
| 7    | 修改 `chat_composer.dart`：替换 Overlay 为指示条，Column 布局，状态路由                       | 步骤 6     |
| 8    | 删除 `voice_recording_overlay.dart`                                                           | 步骤 7     |
| 9    | 修改 `chat_app_bar.dart`：移除 `_buildBluetoothIcon`                                          | 无         |
| 10   | 删除 `bluetooth_recording_banner.dart`                                                        | 无         |
| 11   | 修改 `voice_chat_orchestrator.dart`：新增无效语音通知                                         | 无         |
| 12   | 修改 `chat_screen.dart`：接入指示条状态、接入无效语音监听                                     | 步骤 7, 11 |
| 13   | 移除 `InputModeProvider`（文件 + injection.dart 引用）                                        | 步骤 3     |
| 14   | 运行 `dart format . && flutter analyze`，修复问题                                             | 全部       |

---

## 7. 验证清单

- [ ] 底部左侧显示电话图标（idle 灰色 `Icons.phone_in_talk`），点击进入 VAD 对话模式
- [ ] 进入对话模式后，电话图标变蓝+呼吸脉动，再次点击退出
- [ ] VAD 检测到语音 → 指示条浮现绿色波形 + "录音中"
- [ ] VAD 识别到无效语音 → 指示条变红 + "识别到无效语音" → 1.2s 后隐藏
- [ ] 长按输入框 → 指示条浮现绿色波形 + "松开发送，上滑取消"
- [ ] 长按上滑 → 指示条变红 + "已取消" → 1.2s 后隐藏
- [ ] 长按松开 → 发送消息 + 指示条隐藏
- [ ] 指示条不遮挡输入框，紧贴输入框上方
- [ ] AppBar 无对话模式图标
- [ ] 无 `BluetoothRecordingBanner` 横幅
- [ ] 无麦克风图标，无"按住说话"模式切换
- [ ] 文字输入始终可用（打字+VAD可并行）
- [ ] TextField 激活后左侧仍显示电话图标（❗ Review 补充验证）
- [ ] `flutter analyze` 无错误

---

## 8. 风险点

| 风险                                       | 影响                       | 缓解                                                                                  |
| ------------------------------------------ | -------------------------- | ------------------------------------------------------------------------------------- |
| 长按手势与输入框点击冲突                   | 可能导致输入框无法获得焦点 | 长按阈值设为 150ms（当前值），仅在 `!_isTextFieldActive` 时绑手势，短按仍可激活输入框 |
| VAD 振幅数据源可能延迟                     | 指示条波形不够实时         | `audioChunkStream` 的 PCM 流是实时的，emit 间隔 <100ms                                |
| `InputModeProvider` 被其他组件引用         | 移除可能导致编译错误       | 全局搜索仅 `chat_composer.dart` 和 `injection.dart` 引用，已列入变更清单              |
| 指示条频繁出现/消失造成闪烁                | 体验差                     | 用 `AnimationController` 做最小显示时间（300ms），避免闪现即消失                      |
| 录音 Provider 状态与 Orchestrator 状态竞争 | 指示条状态跳变             | `ChatComposer` 做单一状态路由，确保同一时刻只有一个源驱动指示条（❗ Review 补充）     |
