# Phase 7：VAD 连续对话模式（V0.2）

> 目标：实现 VAD 驱动的连续对话模式，用户说话自动开始/结束录音，支持 Barge-in 打断。
> 预估时间：2-3 周
> **状态：⚠️ 核心代码已实现，待实机验证**

---

## 7.1 技术选型变更

### 7.1.1 VAD：Silero VAD via sherpa_onnx

| 对比项 | WebRTC VAD（原方案） | Silero VAD via sherpa_onnx（当前） |
|--------|---------------------|-----------------------------------|
| 准确率 | 中（易误触发/漏触发） | 高（深度学习模型） |
| 延迟 | ~10ms | ~30ms |
| 体积 | 极小（C 库 ~50KB） | ~2MB（ONNX 模型） |
| 集成方式 | NDK 编译 + FFI（复杂） | sherpa_onnx 插件内置（零额外配置） |
| 静音尾端检测 | 需自己实现 | 内置 |
| 抗噪能力 | 一般 | 强 |

**决策**: 放弃 WebRTC VAD + NDK/FFI 方案，改用 sherpa_onnx 内置 Silero VAD。

### 7.1.2 ASR：SenseVoice via sherpa_onnx

| 对比项 | 讯飞 IAT（原方案） | SenseVoice via sherpa_onnx（当前） |
|--------|-------------------|-----------------------------------|
| 中英混合 | 差（deepseek → deep sick） | 好（deepseek → deepseek） |
| 成本 | 有免费额度限制 | 完全免费 |
| 网络 | 必须联网 | 离线运行 |
| 延迟 | ~500ms（网络） | ~100ms（本地） |
| 模型大小 | 无 | ~130MB |
| 息屏可用 | 依赖网络 | 无需网络 |
| 支持语言 | 中文 | 中/英/日/韩/粤语 |

**决策**: 主选 SenseVoice 端侧 ASR，讯飞保留为在线备选。

---

## 7.2 核心模块

### 7.2.1 sherpa_onnx 集成

- [x] 添加依赖 `sherpa_onnx: ^1.13.2`
- [x] 模型文件放入 assets：
  - `silero_vad.onnx`（VAD 模型，~2MB）
  - `sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/model.int8.onnx`（ASR 模型，~130MB）
  - `tokens.txt`（词表）
- [x] 首次启动从 assets 解压到应用目录
- [x] `SherpaOnnxModelManager` 管理模型路径和下载状态

**文件**: [lib/services/sherpa_onnx_model_manager.dart](file:///d:/Repos/LLM/lib/services/sherpa_onnx_model_manager.dart)

### 7.2.2 AEC 录音（原生层）

- [x] `AecAudioRecorder.kt`：使用 `VOICE_COMMUNICATION` 音频源创建 `AudioRecord`
- [x] Android 自动启用系统 AEC（声学回声消除）
- [x] 附加 `AcousticEchoCanceler` + `NoiseSuppressor`
- [x] 通过 EventChannel 实时推送 PCM 16bit 帧给 Flutter
- [x] 支持检测 AEC 是否可用，不可用时降级

**文件**: [android/app/src/main/kotlin/com/zlj/voicechat_app/AecAudioRecorder.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/AecAudioRecorder.kt)

### 7.2.3 VAD + ASR Service

- [x] `SherpaOnnxVadAsrService`：封装 VAD + ASR 流水线
- [x] 初始化：加载 Silero VAD + SenseVoice 识别器
- [x] `startListening()`：启动 AEC 录音，开始 VAD 检测
- [x] `processAudioChunk()`：处理音频帧，512 样本/窗口
- [x] 预录音缓冲：300ms 环形缓冲区（避免漏掉开头）
- [x] VAD 事件：`speechStart` / `speechEnd`
- [x] ASR 识别：语音端点后自动识别，通过 Stream 输出结果
- [x] `stopListening()`：停止录音，flush 剩余音频
- [x] 支持动态重建 VAD 实例（设置变更时）

**VAD 参数**:
| 参数 | 默认值 | 说明 |
|------|--------|------|
| threshold | 0.5 | 语音概率阈值 |
| minSilenceDuration | 3.0s | 静默超时（可配置） |
| minSpeechDuration | 0.5s | 最短语音时长 |
| windowSize | 512 | 检测窗口大小 |
| maxSpeechDuration | 8.0s | 最长语音时长 |
| numThreads | 1 | VAD 推理线程数 |

**文件**: [lib/services/sherpa_onnx_vad_asr_service.dart](file:///d:/Repos/LLM/lib/services/sherpa_onnx_vad_asr_service.dart)

### 7.2.4 VoiceChatOrchestrator（状态机）

- [x] 状态机：`idle → listening → recording → processing → speaking`
- [x] `enterConversationMode()`：初始化 VAD+ASR，进入 listening
- [x] `exitConversationMode()`：停止所有，回到 idle
- [x] `toggleConversationMode()`：蓝牙按键触发
- [x] `onVadSpeechStart()`：VAD 检测人声 → recording
- [x] `onVadSpeechEnd()`：VAD 检测静音 → 停止录音 → ASR
- [x] `_processWithLlm()`：ASR 结果 → LLM 流式请求
- [x] `_onLlmStreamComplete()`：LLM 完成 → TTS 播放 → speaking
- [x] `onTtsPlaybackComplete()`：TTS 完成 → 恢复 listening
- [x] `_handleBargeIn()`：speaking 时 VAD 检测人声 → 停止 TTS → 新录音
- [x] 自动创建 Chat（对话模式下无当前 Chat 时）
- [x] 首条消息自动生成 Chat 标题
- [x] TTS 播放时动态调高 VAD 阈值（防回声误触）

**文件**: [lib/providers/voice_chat_orchestrator.dart](file:///d:/Repos/LLM/lib/providers/voice_chat_orchestrator.dart)

---

## 7.3 交互映射

| 耳机操作 | 当前行为 | 说明 |
|----------|----------|------|
| 单击/双击 | Toggle 对话模式 | 进入/退出连续对话模式 |
| 对话模式内说话 | VAD 自动录音 | 无需按键 |
| TTS 播放时说话 | Barge-in 打断 | 停止 TTS，开始新录音 |

> 说明：耳机触摸的具体映射由耳机固件决定。App 无法区分单击/双击/长按，只能收到系统转译后的 KEYCODE。因此用"任意媒体按键"Toggle 对话模式即可。

---

## 7.4 对话上下文策略

| 场景 | 行为 |
|------|------|
| 进入对话模式 | 使用当前聊天（保持上下文，多轮对话） |
| 对话中 | 所有轮次追加到同一 Chat |
| 退出再进入 | 继续同一 Chat（用户未主动新建则不新建） |
| 识别到"新对话"/"重新开始" | 自动新建 Chat（smart 模式） |

---

## 7.5 全双工 Barge-in

**前提**: TTS 播放时麦克风不会把 AI 回声误判为用户说话。

| 层级 | 方案 | 状态 |
|------|------|------|
| 音频源 | `MediaRecorder.AudioSource.VOICE_COMMUNICATION` | ✅ |
| 音效 | `AcousticEchoCanceler` + `NoiseSuppressor` | ✅ |
| VAD 阈值 | TTS 播放时从 0.5 调高到 0.5（待调优） | ⚠️ |
| 降级 | 设备不支持 AEC → 回退 + 更高阈值 | ✅ |

**流程**:
1. TTS 播放期间，VAD **持续监听**（音频源已消回声）
2. VAD 检测到用户说话 → 立即停止 TTS → 新录音
3. TTS 播完后恢复正常 VAD 阈值 → listening

---

## 7.6 实施分步（已完成）

### Step 1：VoiceChatOrchestrator 状态机 + 蓝牙 Toggle 对话模式 ✅
- 实现 Orchestrator 状态机
- 修改 VoiceChatServiceProvider：按键 → Toggle 对话模式
- UI 反馈：通知栏/横幅显示"对话模式"状态

### Step 2：集成 sherpa_onnx（VAD + ASR）✅
- 添加 `sherpa_onnx: ^1.13.2` 依赖
- 下载 SenseVoice 模型，放入 assets
- 实现 VAD + ASR 协作：持续录音 → VAD 帧检测 → 检测到语音端点 → ASR 识别

### Step 3：VAD → ASR → LLM 串联 ✅
- VAD speech end → 停止录音 → ASR 识别
- ASR 完成 → LLM 流式请求
- 预录音缓冲（300ms 环形缓冲区）

### Step 4：LLM → TTS → 回到 VAD 监听 ✅
- LLM 完成 → TTS 播放
- TTS 完成 → 恢复 VAD 监听（循环）

### Step 5：全双工 Barge-in ✅
- 原生层用 `VOICE_COMMUNICATION` 音频源录音（Android 自动 AEC）
- 附加 `AcousticEchoCanceler` + `NoiseSuppressor`
- TTS 播放期间 VAD 持续监听，检测人声即停止 TTS → 新录音
- TTS 播放时 VAD 阈值调高（待调优）
- 设备不支持 AEC 时降级

### Step 6：实机验证 ⏳
- [ ] sherpa_onnx 在红米 K40 上运行
- [ ] VAD 阈值调优（安静环境 / 嘈杂环境）
- [ ] Barge-in 效果验证
- [ ] 耗电测试（对话模式 30 分钟）

---

## 完成标志

戴上耳机 → 按一下进入对话模式 → 自然说话 → VAD 自动录音 → AI 回答并朗读 → TTS 时插话可打断 → 再次按一下退出对话模式

---

## 常见问题

| 问题 | 解决 |
|------|------|
| sherpa_onnx 初始化失败 | 检查模型文件是否已正确解压到应用目录 |
| VAD 误触发 | 提高 threshold，增加 minSpeechDuration |
| VAD 漏触发 | 降低 threshold，检查麦克风权限 |
| Barge-in 不灵敏 | 检查 AEC 是否可用，调高 TTS 时 VAD 阈值 |
| 持续监听耗电高 | 仅在对话模式时持续录音，idle 状态不录 |
| 模型下载/解压慢 | 首次启动需要 ~10s 解压 130MB 模型，后续直接加载 |
| NDK 编译失败 | 已废弃 NDK/FFI 方案，改用 sherpa_onnx 插件 |
