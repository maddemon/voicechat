# VoiceChat App 优化计划

## 问题分析

经过代码分析，以下是要解决的问题和缺失的功能：

### 缺失功能清单（来自前开发者未完成项）

1. **语言设置UI** - `asrLanguageCode` 和 `asrMultiLangEnabled` 已存在于 `AppSettings`，但 `AsrConfigCard` 未添加语言下拉列表和多语言开关
2. **SoundAlertProvider 未注册到 DI** - `injection.dart` 的 `InjectedProviders` 缺少 `SoundAlertProvider` 注册，且音效资源文件 `sounds/` 目录不存在
3. **BargeInDetectionService.feedAudioChunk 未被调用** - 二次确认机制需要喂入实际音频数据，但当前代码中无调用
4. **VAD/录音时长设置UI** - `settings_screen` 未添加相关控件
5. **手动录音 VoiceButton 集成** - `voice_button.dart` 未改用 `startManualRecording/stopManualRecording`
6. **输入模式切换 ChatComposer 集成** - `ChatComposer` 未接入 `InputModeProvider`

### 原用户需求的6个问题

1. VDA功能与语音键盘的冲突处理
2. TTS播放与语音输入的交互逻辑
3. 深度思考模式下的语音交互功能
4. 语言识别配置功能
5. 语音播报状态下的交互问题
6. Chat界面返回功能异常

---

## 实施步骤

### 步骤 1: 修复 Chat 界面返回功能（问题6）

**文件**：`lib/app.dart`

**修改**：在 `_AppShellState` 的 `PopScope` 中，为 `/chat` 路径设置 `canPop: true`，其他路径保持原有逻辑。

---

### 步骤 2: 修复 SoundAlertProvider 集成

**文件**：`lib/injection.dart`

**修改**：
1. 导入 `SoundAlertProvider`
2. 在 `configureDependencies()` 中注册 `SoundAlertProvider`（需要 `SoundAlertService`）
3. 在 `InjectedProviders` 的 `MultiProvider` 中添加 `ChangeNotifierProvider` for `SoundAlertProvider`

**文件**：`lib/app.dart`

**修改**：在 `_bindProviders()` 中，将 `SoundAlertProvider` 绑定到 `VoiceChatOrchestrator`。

**文件**：`pubspec.yaml`

**修改**：添加 `sounds/` 目录到 assets：
```yaml
assets:
  - sounds/
```

**新文件**：`sounds/send_success.wav`, `sounds/llm_start.wav`, `sounds/llm_complete.wav`
（由于这是音频资源文件，需要实际创建或使用现有音频。当前代码已引用这些路径，但目录和文件不存在。建议先创建占位文件或使用系统默认音效。）

---

### 步骤 3: 添加 VDA 暂停/恢复机制（问题1）

**文件**：`lib/providers/voice_chat_orchestrator.dart`

**修改内容**：
1. 添加 `_isVdaPaused` 私有状态变量和 `isVdaPaused` getter
2. 添加 `pauseVdaForVoiceKeyboard()` 方法：暂停VDA监听，取消VAD订阅
3. 添加 `resumeVdaForVoiceKeyboard()` 方法：恢复VDA监听
4. 修改 `startManualRecording()`：如果VDA在对话模式下自动暂停

**文件**：`lib/screens/chat_screen.dart`

**修改内容**：
1. 在 `onVoiceStart` 回调中，检查 `VoiceChatServiceProvider.isInConversationMode`
2. 如果VDA处于对话模式，调用 `orchestrator.pauseVdaForVoiceKeyboard()`
3. 在 `_handleVoiceSend()` 完成后，调用 `orchestrator.resumeVdaForVoiceKeyboard()`

---

### 步骤 4: 简化 TTS 打断逻辑（问题2和5）

**文件**：`lib/providers/voice_chat_orchestrator.dart`

**修改内容**：
1. 在 `startManualRecording()` 中增加：如果 `_mode == ConversationMode.speaking`，直接调用 `_executeBargeIn()`
2. 简化 `_handleBargeIn()`：移除 `BargeInDetectionService` 二次确认流程，直接调用 `_executeBargeIn()`

---

### 步骤 5: 添加深度思考模式语音打断（问题3）

**文件**：`lib/providers/voice_chat_orchestrator.dart`

**修改内容**：
1. 在 `_onVadSpeechStart()` 中添加 `processing` 状态处理
2. 新增 `_handleThinkingBargeIn()` 方法：取消LLM流，保存已识别内容，切换回录音模式
3. 在 `_onAsrResult()` 中处理打断后的消息合并和重新发送

---

### 步骤 6: 添加 ASR 语言选择 UI（问题4）

**文件**：`lib/screens/settings/asr_config_card.dart`

**修改内容**：
1. 在模型状态下方添加语言选择下拉菜单
2. 监听 `SettingsProvider` 获取当前 `asrLanguageCode`
3. 语言选项映射：`zh`→中文, `en`→英文, `ja`→日语, `ko`→韩语, `fr`→法语, `de`→德语, `es`→西班牙语
4. 选择变化时调用 `SettingsProvider.updateAsrLanguage()` 持久化
5. 同时添加多语言开关（对应 `asrMultiLangEnabled`）
6. 通知 `VoiceChatOrchestrator.vadAsrService` 更新语言配置

---

### 步骤 7: 添加 VAD/录音时长设置 UI

**文件**：`lib/screens/settings_screen.dart`

**修改内容**：
1. 添加 `interruptDelayMs` 滑块控件（打断延迟）
2. 添加 `audioDetectionThreshold` 滑块控件（音频检测阈值）
3. 添加 `maxRecordingDurationMs` 滑块控件（最大录音时长）

---

### 步骤 8: VoiceButton 集成手动录音

**文件**：`lib/widgets/voice_composer/voice_button.dart`

**修改内容**：
1. 将长按事件改为调用 `startManualRecording/stopManualRecording`
2. 移除对 `RecordingProvider` 的直接依赖，改为通过 `VoiceChatOrchestrator` 控制

**文件**：`lib/widgets/voice_composer.dart`

**修改内容**：
1. 更新长按逻辑以使用 `VoiceChatOrchestrator.startManualRecording/stopManualRecording`
2. 确保与VDA暂停/恢复机制协同工作

---

### 步骤 9: ChatComposer 接入 InputModeProvider

**文件**：`lib/screens/chat/chat_composer.dart`

**修改内容**：
1. 监听 `InputModeProvider` 的状态变化
2. 根据 `InputModeProvider.currentMode` 决定显示语音输入或文字输入
3. 当用户在语音按钮和文本输入间切换时，同步更新 `InputModeProvider`

---

### 步骤 10: 修复 BargeInDetectionService feedAudioChunk 调用

**文件**：`lib/providers/voice_chat_orchestrator.dart`

**修改内容**：
1. 在 `_handleBargeIn()` 中，调用 `_bargeInDetection.startDetection()` 时喂入当前音频数据
2. 在VAD监听期间，定期将音频数据喂入 `_bargeInDetection.feedAudioChunk()`
3. 或者：如果简化为直接打断（步骤4），则移除此二次确认机制，不再需要 `feedAudioChunk`

---

## 验证标准

1. **步骤1**：从首页进入Chat界面后，点击返回按钮可以正常返回
2. **步骤2**：音效系统正常工作，`SoundAlertProvider` 正确注册到DI
3. **步骤3**：VDA开启时使用语音键盘发送消息，VDA自动暂停，仅发送一条消息
4. **步骤4**：TTS播放期间按住语音键盘说话，TTS立即停止并开始录音
5. **步骤5**：深度思考模式下说话，思考过程停止，重新发送合并后的消息
6. **步骤6**：设置界面可以选择ASR语言，识别结果使用设置的语言
7. **步骤7**：设置界面可以调整VAD/录音时长相关参数
8. **步骤8**：语音按钮使用新的手动录音API
9. **步骤9**：输入模式切换通过 `InputModeProvider` 统一管理
10. **步骤10**：BargeIn检测正确喂入音频数据或已移除二次确认机制
