# 技术栈方案 — VoiceChat App

## 1. 技术选型总览

| 层面       | 选型                                | 版本       | 说明                            |
| ---------- | ----------------------------------- | ---------- | ------------------------------- |
| 跨平台框架 | Flutter                             | 3.24+      | 底层控制力强，音频/蓝牙生态成熟 |
| 语言       | Dart                                | 3.x        | AI 辅助下学习成本极低           |
| 状态管理   | Provider                            | ^6.1.0     | ChangeNotifier 模式             |
| 路由       | go_router                           | ^14.0.0    | 声明式路由                      |
| 录音       | AecAudioRecorder (原生 Kotlin)      | -          | VOICE_COMMUNICATION + AEC/NS    |
| VAD        | Silero VAD via sherpa_onnx          | ^1.13.2    | 端侧深度学习 VAD，准确率高        |
| TTS        | NativeTts (MethodChannel)           | -          | 系统 TTS 引擎，flutter_tts 已废弃 |
| ASR        | SenseVoice via sherpa_onnx          | ^1.13.2    | 端侧离线 ASR，中英混合好          |
| LLM        | DeepSeek API (OpenAI 兼容)          | REST + SSE | 流式输出                        |
| 本地存储   | drift (SQLite ORM)                  | ^2.11.0    | 类型安全，含迁移策略              |
| 后台服务   | 原生 Kotlin (Foreground Service)    | -          | 息屏保活                        |
| 蓝牙按键   | 原生 Kotlin (MediaSession + 无障碍) | -          | 策略 A + 策略 B                 |
| DI         | get_it                              | ^7.7.0     | 依赖注入                        |

---

## 2. 核心依赖清单

```yaml
dependencies:
  flutter:
    sdk: flutter

  # 状态管理
  provider: ^6.1.0

  # 路由
  go_router: ^14.0.0

  # DI
  get_it: ^7.7.0

  # 录音 + VAD + ASR
  sherpa_onnx: ^1.13.2

  # TTS（已废弃 flutter_tts，改用原生 MethodChannel）
  # flutter_tts: ^4.0.0  # ❌ Android 11+ 包可见性限制

  # 数据库
  drift: ^2.11.0
  sqlite3_flutter_libs: ^0.5.0

  # 网络请求
  dio: ^5.4.0

  # 蓝牙
  # flutter_blue_plus: ^1.32.0  # 当前未使用

  # 工具
  uuid: ^4.4.0
  path_provider: ^2.1.0
  path: ^1.9.0
  shared_preferences: ^2.2.0
  flutter_secure_storage: ^9.2.0
  intl: ^0.19.0
  file_picker: ^8.0.0
  crypto: ^3.0.0
  permission_handler: ^11.3.0
  html: ^0.15.0
  xml: ^7.0.1
  web_socket_channel: ^3.0.0
  flutter_markdown_plus: ^1.0.7

  # UI
  flutter_chat_core: ^2.0.0
  flutter_chat_ui: ^2.0.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0
  drift_dev: ^2.11.0
  build_runner: ^2.4.0
  sqlite3: ^2.0.0
  mockito: ^5.4.0
```

---

## 3. 各模块选型详解

### 3.1 跨平台框架：Flutter

**核心依赖**: 见上表。

---

### 3.2 语音识别 (ASR)：SenseVoice via sherpa_onnx

**选型理由**:

- 端侧离线运行，无网络延迟（~100ms vs 讯飞 ~500ms）
- 中英混合准确率高（deepseek → deepseek，讯飞 → deep sick）
- 完全免费，无额度限制
- 息屏无需网络可用
- 支持 中/英/日/韩/粤语
- 与 Silero VAD 共用 sherpa_onnx 依赖

**模型**: `sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17`（~130MB，首次启动从 assets 解压）

**备选方案**:
| 服务 | 优点 | 缺点 |
|------|------|------|
| 讯飞 IAT | 国内网络好 | 需联网，中英混合差，有额度限制 |
| Paraformer | 离线，支持方言 | 模型更大 |

**文件**: [lib/services/sherpa_onnx_vad_asr_service.dart](file:///d:/Repos/LLM/lib/services/sherpa_onnx_vad_asr_service.dart)

---

### 3.3 大模型 (LLM)：DeepSeek API

**选型理由**:

- 兼容 OpenAI 格式，未来切换模型零成本
- 国内可直接访问，延迟低
- 价格极低（输入 0.5元/M tokens，输出 2元/M tokens）
- 上下文 128K，适合长对话

**API 兼容性**:

```dart
// OpenAI 兼容格式
class ChatCompletionRequest {
  final String model;
  final List<Map<String, String>> messages;
  final bool stream;
  final double? temperature;

  ChatCompletionRequest({
    required this.model,
    required this.messages,
    this.stream = true,
    this.temperature = 0.7,
  });
}
```

**支持的模型**:

- DeepSeek Chat / DeepSeek Reasoner
- OpenAI GPT-4o / GPT-4o-mini
- Anthropic Claude 3.5 Sonnet（通过 API 转换层）
- 阿里通义千问

---

### 3.4 语音合成 (TTS)：NativeTtsService.kt + MethodChannel

**选型演进**:

| 阶段 | 方案 | 状态 | 说明 |
|------|------|------|------|
| 初期 | flutter_tts | ❌ 废弃 | Android 11+ 包可见性限制导致 not bound |
| 当前 | NativeTtsService.kt + MethodChannel | ✅ | 原生 TextToSpeech，稳定可靠 |
| V2 | Edge TTS | ⏳ 计划中 | 免费、音质接近自然人声 |

**当前方案**: 原生 `android.speech.tts.TextToSpeech` + MethodChannel

**已踩坑**: `flutter_tts` speak failed: not bound to TTS engine → 根因是 Android 11+ 包可见性限制 → 解法：改用原生 `TextToSpeech` + MethodChannel + Manifest `<queries>` 声明。

**升级路径（付费版）**:
| 服务 | 特点 | 价格 |
|------|------|------|
| Edge TTS | 自然人声，支持多种中文角色 | 免费 |
| 讯飞语音合成 | 好，~200ms | 有免费额度 |
| OpenAI TTS | 质量最高 | $0.015/1K chars |
| 火山引擎 TTS | 角色丰富 | 2元/万次 |

---

### 3.5 本地存储：drift (SQLite ORM)

**为什么用 drift**:

- sqflite 是底层 SQLite 封装
- drift 是类型安全的 ORM，支持编译时类型检查
- 接近 Room（Android）/ Core Data（iOS）的体验
- 支持数据库迁移（当前 schemaVersion=4）

**表结构**:

```dart
// Projects 表
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get systemPrompt => text().withDefault(const Constant(''))();
  TextColumn get summary => text().withDefault(const Constant(''))();
  TextColumn get model => text().withDefault(const Constant('deepseek-chat'))();
  RealColumn get temperature => real().withDefault(const Constant(0.7))();
  TextColumn get documents => text().withDefault(const Constant('[]'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// Chats 表（v2 新增）
class Chats extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().nullable()();
  TextColumn get title => text().withDefault(const Constant('新对话'))();
  TextColumn get summary => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// Messages 表
class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get chatId => text()();
  TextColumn get role => text()();
  TextColumn get content => text()();
  DateTimeColumn get timestamp => dateTime()();
  TextColumn get audioPath => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
```

---

### 3.6 录音：AecAudioRecorder (原生 Kotlin)

**选型理由**:

- 使用 `MediaRecorder.AudioSource.VOICE_COMMUNICATION`
- Android 自动启用系统 AEC（声学回声消除）
- 附加 `AcousticEchoCanceler` + `NoiseSuppressor`
- 通过 EventChannel 实时推送 PCM 16bit 帧给 Flutter VAD
- 支持 Barge-in（TTS 播放时录音）

**文件**: [android/app/src/main/kotlin/com/zlj/voicechat_app/AecAudioRecorder.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/AecAudioRecorder.kt)

---

### 3.7 VAD：Silero VAD via sherpa_onnx

**选型理由**:

- Silero VAD 是深度学习模型，准确率远超 WebRTC VAD
- sherpa_onnx 插件内置，零额外 NDK/FFI 配置
- 内置静音尾端检测（epd），无需自己实现
- 抗噪能力强，适合蓝牙耳机场景
- 与 SenseVoice ASR 共用一个依赖

**集成方式**:

```dart
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

final vad = sherpa.VoiceActivityDetector(
  config: sherpa.VadModelConfig(
    sileroVad: sherpa.SileroVadModelConfig(
      model: vadModelPath,
      threshold: 0.5,
      minSilenceDuration: 3.0,
      minSpeechDuration: 0.5,
      windowSize: 512,
      maxSpeechDuration: 8.0,
    ),
    numThreads: 1,
    debug: false,
  ),
  bufferSizeInSeconds: 60,
);
```

**已废弃**: WebRTC VAD（NDK 编译 + FFI 复杂，准确率低，无内置尾端检测）

---

### 3.8 SSE 解析：dio 流式响应

**为什么用 dio**:

- dio 已是我们统一的 HTTP 客户端
- dio 原生支持 `ResponseType.stream`，流式解析更简洁
- dio 支持拦截器，方便统一处理认证、日志、重试

---

## 4. 开发环境要求

| 工具           | 版本    | 用途                       |
| -------------- | ------- | -------------------------- |
| Flutter SDK    | >= 3.24 | 跨平台框架                 |
| Dart SDK       | >= 3.0  | 语言                       |
| Android Studio | 最新    | Android SDK + 模拟器       |
| VS Code        | 最新    | 代码编辑器（Flutter 插件） |
| Git            | 最新    | 版本控制                   |
| NDK            | -       | 已废弃（sherpa_onnx 替代） |

---

## 5. 第三方服务账号清单

| 服务         | 用途           | 注册地址               | MVP 是否需要 |
| ------------ | -------------- | ---------------------- | ------------ |
| DeepSeek     | LLM API        | platform.deepseek.com  | ✅ 必需      |
| 讯飞开放平台 | ASR（在线备选）  | xfyun.cn               | ❌ V2 备选   |
| GitHub       | 代码托管       | github.com             | ✅ 推荐      |

---

## 6. 目标设备

| 设备             | 型号    | Android 版本 | 优先级             |
| ---------------- | ------- | ------------ | ------------------ |
| 红米 K40         | MIUI 14 | Android 13   | P0（主力开发机）   |
| 小米运动蓝牙耳机 | -       | -            | P0（主力测试耳机） |

**MIUI 特殊注意**:

- 需要引导用户关闭"耳机唤醒小爱同学"
- 需要引导用户设置省电白名单
- 需要引导用户开启自启动权限
- 需要引导用户锁定多任务卡片

---

## 7. 交互模式演进

| 版本 | 模式               | 说明                             |
| ---- | ------------------ | -------------------------------- |
| V0.1 | 按键触发           | 双击/单击耳机按键，跑通核心闭环  |
| V0.2 | 连续对话模式       | VAD 持续监听 + Barge-in 打断 + 状态机驱动 |
| V0.3 | 混合模式           | 默认 VAD，可切换按键，参数可调   |
| V1.0 | 智能混合           | 根据场景自动选择最佳模式         |

**VAD 参数（可配置）**:

| 参数         | 默认值    | 说明                             |
| ------------ | --------- | -------------------------------- |
| 最短语音时长 | 500ms     | 低于此时长视为噪声               |
| 静默超时     | 3.0s      | 不说话超过此时长认为一轮结束     |
| VAD 阈值     | 0.5       | Silero VAD 语音概率阈值          |
| TTS 时阈值   | 0.5       | TTS 播放时提高阈值，防回声误触（待调优） |
| 预录音缓冲   | 300ms     | 检测到语音后回溯录音，避免漏开头 |
