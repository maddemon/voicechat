# 蓝牙连续对话模式 — 技术设计文档

> 目标：实现"双击耳机进入对话模式 → VAD 持续监听 → 说话自动录音 → AI 回复 TTS → 可打断 → 双击退出"的完整体验。
> 状态：**开发中，核心代码已实现**

---

## 1. 背景与目标

### 1.1 现状

- ✅ 蓝牙耳机双击可触发录音 Toggle（MediaSession 标准方案已验证）
- ✅ ASR（讯飞）、LLM（DeepSeek）、TTS（原生 TextToSpeech + MethodChannel）链路已通
- ❌ 每轮对话需要双击两次（开始+停止），体验割裂
- ❌ TTS 播放时无法打断（用户说话被忽略）
- ❌ 录音与 TTS 未协调（回声问题）

### 1.2 目标体验

对标豆包"打电话模式"：

```
双击耳机 → 进入对话模式（VAD 持续监听）
  ├─ 用户说话 → VAD 检测人声 → 自动录音
  ├─ 用户停顿 → VAD 检测静音 → 停止录音 → ASR → LLM → TTS
  ├─ TTS 播放中用户插话 → Barge-in → 停止 TTS → 新一轮录音
  └─ 再次双击 → 退出对话模式
```

---

## 2. 技术方案总览

### 2.1 模块架构

```
┌─────────────────────────────────────────────────────────┐
│                  VoiceChatOrchestrator                  │
│              （对话模式总调度，状态机驱动）                │
├─────────┬──────────┬──────────┬──────────┬──────────────┤
│ VAD     │ Recorder │ ASR      │ LLM      │ TTS          │
│ Silero  │ record   │ 讯飞     │ DeepSeek │ NativeTts    │
│         │ +AEC     │          │          │ / EdgeTTS    │
└─────────┴──────────┴──────────┴──────────┴──────────────┘
         ↑                                        ↑
    ┌────────────┐                         ┌──────────────┐
    │ AudioTrack │                         │ SilentAudio  │
    │ (录音流)    │                         │ (保活静音流)  │
    └────────────┘                         └──────────────┘
```

### 2.2 状态机

```
              双击进入
  [idle] ──────────────→ [listening]（VAD 监听中）
                            │
                   VAD 检测到人声
                            │
                            ▼
                       [recording]（录音中）
                            │
                   VAD 检测静音超时
                            │
                            ▼
                       [processing]（ASR → LLM 流式）
                            │
                      LLM 流式完成
                            │
                            ▼
                       [speaking]（TTS 播放中，VAD 持续监听）
                            │
                 ┌──────────┴──────────┐
                 │ TTS 播完            │ VAD 检测到用户说话（Barge-in）
                 ▼                     ▼
            [listening]           [recording]（停止 TTS，新录音）
                            │
                     双击退出
                            │
                            ▼
                        [idle]
```

---

## 3. 核心模块设计

### 3.1 VAD + ASR 选型：sherpa_onnx

`sherpa_onnx` (pub.dev: `sherpa_onnx: ^1.13.2`) 是一个全功能端侧语音引擎，同时支持 **VAD（Silero VAD）** 和 **ASR（SenseVoice）**，一套依赖解决两个需求。

#### VAD：Silero VAD（sherpa_onnx 内置）

| 对比项 | WebRTC VAD（当前 tech-stack） | Silero VAD via sherpa_onnx |
|--------|-------------------------------|---------------------------|
| 准确率 | 中（易误触发/漏触发） | 高（深度学习模型） |
| 延迟 | ~10ms | ~30ms |
| 体积 | 极小（C 库 ~50KB） | ~2MB（ONNX 模型） |
| 集成方式 | NDK 编译 + FFI（复杂） | sherpa_onnx 插件内置（零额外配置） |
| 静音尾端检测 | 需自己实现 | 内置 |
| 抗噪能力 | 一般 | 强 |

#### ASR：SenseVoice（sherpa_onnx 内置）

| 对比项 | 讯飞 IAT（当前） | SenseVoice via sherpa_onnx |
|--------|------------------|---------------------------|
| 中英混合 | 差（deepseek → deep sick） | 好（deepseek → deepseek） |
| 成本 | 有免费额度限制 | 完全免费 |
| 网络 | 必须联网 | 离线运行 |
| 延迟 | ~500ms（网络） | ~100ms（本地） |
| 模型大小 | 无 | ~130MB |
| 息屏可用 | 依赖网络 | 无需网络 |
| 支持语言 | 中文 | 中/英/日/韩/粤语 |

**模型**：`sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17`

**推荐同时切换 VAD 和 ASR 为 sherpa_onnx**：
- 一个依赖同时解决 VAD + ASR，无需 NDK 编译
- 离线运行，息屏无需网络
- 中英混合准确率远超讯飞
- SenseVoice 支持流式识别（配合 VAD 做实时语音端点检测）

**需更新 tech-stack.md：VAD 改为 Silero via sherpa_onnx，ASR 改为 SenseVoice via sherpa_onnx，讯飞 ASR 保留为在线备选。**

### 3.2 AEC（声学回声消除）— 全双工 Barge-in

Barge-in 的前提：TTS 播放时麦克风不会把 AI 回声误判为用户说话。

**采用方案：`VOICE_COMMUNICATION` 音频源 + AEC/NS + VAD 阈值调高**

| 层级 | 方案 | 说明 |
|------|------|------|
| 音频源 | `MediaRecorder.AudioSource.VOICE_COMMUNICATION` | Android 自动启用系统 AEC，录音天然去回声 |
| 音效 | `AcousticEchoCanceler` + `NoiseSuppressor` | 系统自带，附加到 AudioRecord 进一步消噪 |
| VAD | TTS 播放时阈值从 0.5 调高到 0.6 | 防残余回声误触发 |
| 降级 | 设备不支持 AEC → 回退 `MIC` 音频源 + 更高阈值 | 少数设备 AEC 不可用 |

**实现**：原生 Kotlin 层创建 `AecAudioRecorder`，用 `VOICE_COMMUNICATION` 创建 `AudioRecord`，通过 EventChannel 实时推送 PCM 帧给 Flutter VAD。

**全双工流程**：
1. TTS 播放期间，VAD **持续监听**（音频源已消回声）
2. VAD 检测到用户说话 → 立即停止 TTS → 新录音
3. TTS 播完后恢复正常 VAD 阈值 → listening

### 3.3 VoiceChatOrchestrator（对话模式调度器）

```
lib/providers/voice_chat_orchestrator.dart
```

核心职责：
1. 管理状态机（idle → listening → recording → processing → speaking）
2. 协调 VAD、Recorder、ASR、LLM、TTS 的时序
3. 处理 Barge-in（speaking 状态下 VAD 检测人声 → 停止 TTS → 切换到 recording）
4. 暴露状态给 UI（`VoiceChatOrchestrator extends ChangeNotifier`）

关键方法：

| 方法 | 触发条件 | 行为 |
|------|----------|------|
| `enterConversationMode()` | 双击耳机 | 启动 VAD 监听，状态→listening |
| `exitConversationMode()` | 再次双击 | 停止 VAD/录音/TTS，状态→idle |
| `onVadSpeechStart()` | VAD 检测人声 | 开始录音，状态→recording |
| `onVadSpeechEnd()` | VAD 检测静音超时 | 停止录音→ASR，状态→processing |
| `onLlmComplete()` | LLM 流式结束 | 开始 TTS，状态→speaking |
| `onTtsComplete()` | TTS 播放结束 | 恢复 VAD 监听，状态→listening |
| `onBargeIn()` | speaking 时 VAD 检测人声 | 停止 TTS + LLM，开始新录音 |

### 3.4 VAD 与录音的协作

**关键：录音必须持续运行，VAD 在录音流上检测。**

```
持续 AudioRecord（麦克风始终开）
  │
  ├──→ VAD 模块（每帧判断：有人声？）
  │      ├── 人声开始 → 通知 Orchestrator
  │      └── 人声结束 → 通知 Orchestrator
  │
  └──→ WAV 写入（仅在"录音中"状态写入文件）
         ├── recording 状态：写入文件
         └── listening 状态：丢弃（或写入环形缓冲区做预录音）
```

**预录音缓冲**：VAD 判定"人声开始"有 ~200ms 延迟，会截掉开头。用环形缓冲区保留最近 200ms 音频，人声开始时先写缓冲区再写实时数据。

### 3.5 TTS 方案

当前使用原生 `android.speech.tts.TextToSpeech` + MethodChannel（`NativeTtsService.kt`），音质一般但稳定可靠。`flutter_tts` 已证实不可用（Android 11+ 包可见性限制导致 not bound）。

可选升级路径：

| 方案 | 音质 | 延迟 | 成本 | 集成难度 | 推荐 |
|------|------|------|------|----------|------|
| NativeTts（当前） | 一般 | 低 | 免费 | 已完成 | MVP |
| Edge TTS | 好 | ~500ms | 免费 | 低（纯 HTTP） | **推荐** |
| 讯飞语音合成 | 好 | ~200ms | 有免费额度 | 中（已有凭证） | 备选 |
| OpenAI TTS | 极好 | ~1s | $0.015/1K chars | 低（HTTP） | V2 |
| 火山引擎 TTS | 极好 | ~300ms | 2元/万次 | 中 | V2 |

**Edge TTS 推荐**：免费、音质接近自然人声、纯 HTTP 无需 SDK、支持多种中文角色（晓晓、云扬等）。

集成方式：新增 `EdgeTtsService`，与 `TtsService` 实现相同接口，设置页切换。

---

## 4. 交互映射

| 耳机操作 | 当前行为 | 改进后行为 |
|----------|----------|-----------|
| 单击（PLAY_PAUSE） | Toggle 录音 | Toggle 对话模式（进入/退出） |
| 双击（NEXT） | Toggle 录音 | 同上（耳机固件映射，app 收到的都是 KEYCODE） |
| 长按 | 无 | 可选：新建对话 |

> 说明：耳机触摸的具体映射由耳机固件决定。大多数蓝牙耳机：
> - 单击/双击 → `KEYCODE_MEDIA_PLAY_PAUSE` 或 `KEYCODE_MEDIA_NEXT`
> - 长按 → `KEYCODE_MEDIA_PREVIOUS` 或触发语音助手
>
> App 无法区分单击/双击/长按，只能收到系统转译后的 KEYCODE。因此用"任意媒体按键"Toggle 对话模式即可。

---

## 5. 对话上下文策略

| 场景 | 行为 |
|------|------|
| 进入对话模式 | 使用当前聊天（保持上下文，多轮对话） |
| 对话中 | 所有轮次追加到同一聊天 |
| 退出再进入 | 继续同一聊天（用户未主动新建则不新建） |
| 识别到"新对话"/"重新开始" | 自动新建聊天（smart 模式） |
| 长按耳机（PREVIOUS） | 可选：新建对话 |

---

## 6. 新增依赖

| 依赖 | 用途 | 大小 |
|------|------|------|
| `sherpa_onnx: ^1.13.2` | 端侧 VAD + ASR（Silero VAD + SenseVoice） | ~150MB（含模型） |

**可选（TTS 升级）**：
| 依赖 | 用途 |
|------|------|
| `edge_tts`（自封装 HTTP） | Edge TTS 语音合成 |

---

## 7. 需要修改的现有代码

| 文件 | 修改内容 |
|------|----------|
| `VoiceChatMediaSession.kt` | 回调语义改为 Toggle 对话模式 |
| `VoiceChatServiceProvider.dart` | onButtonDown → Toggle 对话模式，不再直接 Toggle 录音 |
| `RecordingProvider.dart` | 持续录音模式（VAD 驱动开始/停止，而非用户手动） |
| `TtsProvider.dart` | 增加 `isSpeaking` 状态暴露，支持外部 stop |
| `ChatProvider.dart` | 蓝牙对话模式下自动 sendAudioMessage |
| `tech-stack.md` | VAD 改为 Silero via sherpa_onnx，ASR 改为 SenseVoice via sherpa_onnx |
| `AndroidManifest.xml` | 移除无障碍相关声明（可选） |

---

## 8. 已踩坑记录

| 坑 | 根因 | 解法 |
|----|------|------|
| `flutter_tts` speak failed: not bound to TTS engine | Android 11+ 包可见性限制，app 看不到 TTS 引擎 | 改用原生 `TextToSpeech` + MethodChannel + Manifest `<queries>` 声明 |
| 蓝牙按键不路由到 MediaSession | 无真实音频输出，系统不认为是活跃媒体播放器 | `SilentAudioPlayer` 写一帧静音激活 MediaSession，300ms 后 pause |
| 录音 ASR 识别为空 | `AUDIOFOCUS_GAIN` 独占焦点，录音器被夺走焦点而停录 | 改为 `AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK`，不抢焦点 |
| SilentAudioPlayer 持续写静音干扰录音 | 某些设备上 AudioTrack 持续输出改变麦克风路由 | 只写一帧静音后 300ms pause，AudioTrack 保持打开但不输出 |
| `Notification.MediaStyle.setMediaSession()` 类型不匹配 | 需要 `MediaSession.Token` 但传入 `MediaSessionCompat.Token` | 改用 `NotificationCompat.MediaStyle` |
| `setShowActionsInCompactView(0)` 崩溃 | 通知无 Action 时索引越界 | 移除该调用 |

---

## 9. 实施分步

### Step 1：VoiceChatOrchestrator 状态机 + 蓝牙 Toggle 对话模式
- 实现 Orchestrator 状态机
- 修改 VoiceChatServiceProvider：按键 → Toggle 对话模式
- UI 反馈：通知栏/横幅显示"对话模式"状态

### Step 2：集成 sherpa_onnx（VAD + ASR）
- 添加 `sherpa_onnx: ^1.13.2` 依赖
- 下载 SenseVoice 模型，放入 assets
- 实现 VAD + ASR 协作：持续录音 → VAD 帧检测 → 检测到语音端点 → ASR 识别
- sherpa_onnx 内置 VAD+ASR 流水线，可直接用

### Step 3：VAD → ASR → LLM 串联
- VAD speech end → 停止录音 → ASR 识别
- ASR 完成 → LLM 流式请求
- 预录音缓冲（环形缓冲区保留 200ms）

### Step 4：LLM → TTS → 回到 VAD 监听
- LLM 完成 → TTS 播放
- TTS 完成 → 恢复 VAD 监听（循环）

### Step 5：全双工 Barge-in
- 原生层用 `VOICE_COMMUNICATION` 音频源录音（Android 自动 AEC）
- 附加 `AcousticEchoCanceler` + `NoiseSuppressor`
- TTS 播放期间 VAD 持续监听，检测人声即停止 TTS → 新录音
- TTS 播放时 VAD 阈值调高（0.6），播完后恢复（0.5）
- 设备不支持 AEC 时降级：MIC 音频源 + 更高阈值

### Step 6：Barge-in 降级兜底
- 检测 `AcousticEchoCanceler.isAvailable()`
- 不可用时回退 `MIC` 音频源，VAD 阈值调更高（0.7）
- 极端情况：设备 AEC 完全无效时，仅支持按键打断

### Step 7：TTS 升级（可选）
- 新增 Edge TTS / 讯飞语音合成
- 设置页 TTS 引擎切换

---

## 10. 风险与待确认

| 风险/待确认项 | 影响 | 建议 |
|---------------|------|------|
| **Silero VAD Flutter 插件成熟度** | 如插件有 bug，需自己封装 ONNX 推理 | 先验证 `silero_vad` 插件可用性 |
| **AEC 效果因设备而异** | 部分设备 AcousticEchoCanceler 不可用或效果差 | `VOICE_COMMUNICATION` 音频源兜底 + VAD 阈值动态调 + 极端情况按键打断 |
| **持续录音功耗** | 麦克风常开耗电增加 | 对话模式才持续录音，idle 状态不录 |
| **耳机按键映射不可控** | 不同耳机单击/双击映射不同 KEYCODE | 已兼容所有媒体 KEYCODE，不影响 |
| **VAD 切换需更新 tech-stack.md** | 与 AGENTS.md 约束 | 需确认是否允许 |
| **无障碍服务是否移除** | 当前仍保留 | 对话模式稳定后可移除 |

---

## 11. 不做的事

- 不做 WebRTC VAD（Silero via sherpa_onnx 替代）
- 不做 NDK 编译 + FFI（sherpa_onnx 插件替代）
- 不做云侧 VAD/ASR（延迟不可接受）
- 不做多语言 VAD（MVP 只中文）
- 不做自定义唤醒词（用耳机按键替代）
- 不做 AEC 自研算法（用系统 API）
- 不回退 `flutter_tts`（已证实 Android 11+ 不可靠）
