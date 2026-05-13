# 技术栈方案 — VoiceChat App

## 1. 技术选型总览

| 层面       | 选型                                | 版本       | 说明                            |
| ---------- | ----------------------------------- | ---------- | ------------------------------- |
| 跨平台框架 | Flutter                             | 3.24+      | 底层控制力强，音频/蓝牙生态成熟 |
| 语言       | Dart                                | 3.x        | AI 辅助下学习成本极低           |
| 状态管理   | Provider / Riverpod                 | 最新       | 声明式，接近 React 思维         |
| 录音       | record (Flutter) + 原生通道         | 最新       | 支持 WAV，16kHz 单声道          |
| VAD        | WebRTC VAD (C) via FFI              | -          | 端侧语音活动检测，低功耗        |
| TTS        | flutter_tts                         | 最新       | 系统 TTS 引擎                   |
| ASR        | 讯飞一句话识别 API                  | REST       | 非流式，松开即识别              |
| LLM        | DeepSeek API (OpenAI 兼容)          | REST + SSE | 流式输出                        |
| 本地存储   | sqflite (drift)                     | 最新       | SQLite ORM，类型安全            |
| 后台服务   | 原生 Kotlin (Foreground Service)    | -          | 息屏保活                        |
| 蓝牙按键   | 原生 Kotlin (MediaSession + 无障碍) | -          | 策略 A + 策略 B                 |

---

## 2. 为什么选 Flutter 而非 React Native

### 2.1 项目特性决定

你的 App 不是常规 CRUD，而是**重度依赖音频、蓝牙、后台保活、端侧 VAD** 的工具。这恰恰是跨平台框架的"鬼门关"。

| 关键能力            | React Native                                 | Flutter                                                  |
| :------------------ | :------------------------------------------- | :------------------------------------------------------- |
| 蓝牙音频 (HFP/A2DP) | 社区库弱，多为 BLE，音频协议基本要写原生桥接 | `flutter_blue_plus` + `audio_session` 成熟，底层处理直接 |
| 后台音频/前台服务   | 受限于 JS 桥异步瓶颈                         | `audio_service` 官方推荐，封在 Engine 里                 |
| 端侧 VAD 集成       | 只能通过原生模块封装，JS 线程不适合实时音频  | 通过 FFI 直接调用 C/C++（WebRTC VAD），延迟极低          |
| 息屏/锁屏控制       | 系统级媒体控件可控，但复杂交互易出坑         | `audio_service` 提供稳定支持                             |
| 国产 ROM 适配       | 需要大量原生代码，JS 层难干预                | Platform Channel + 直接修改原生层，自由度更高            |

**一句话：RN 强在 UI 层，你的项目强依赖平台引擎层。Flutter 的 Engine 自己接管渲染和音频管线，对底层控制力更强。**

### 2.2 你的背景不是障碍

你说"熟悉 React + TS，但没碰过 RN"。这意味着：

1. **RN 对你也不是零门槛**：要学 RN 组件体系、样式系统、导航库、原生桥接、Xcode/Android Studio 配置
2. **AI 消除了 Dart 语法成本**：ChatGPT/Claude 能写出高质量 Dart 代码，你只需要审阅
3. **Flutter 的"全包式"体验更接近 Web 开发者心智**：万物皆 Widget，像搭积木

**真正的时间成本不是"学 Dart"，而是"和原生坑搏斗"。Flutter 替你解决了更多坑。**

### 2.3 独立开发者更快出活

- **Flutter 生态"全家桶"更成熟**：蓝牙 + 音频播放 + 后台服务，`audio_service` + `just_audio` + `flutter_blue_plus` 协作测试充分
- **调试痛点**：RN 原生报错难懂，Flutter 异常抛在 Dart 层，栈轨迹可读
- **热重载**：Flutter 热重载速度极快，状态保持好，RN Fast Refresh 涉及原生模块时常失效

---

## 3. 各模块选型详解

### 3.1 跨平台框架：Flutter

**核心依赖：**

```yaml
dependencies:
  flutter:
    sdk: flutter

  # 状态管理
  provider: ^6.1.0

  # 路由
  go_router: ^14.0.0

  # 录音
  record: ^5.0.0

  # TTS
  flutter_tts: ^4.0.0

  # 数据库
  sqflite: ^2.3.0
  drift: ^2.18.0

  # 网络请求
  dio: ^5.4.0

  # 蓝牙
  flutter_blue_plus: ^1.32.0

  # 音频会话管理
  audio_session: ^0.1.21

  # 后台音频服务
  audio_service: ^0.18.15
  just_audio: ^0.9.42

  # 工具
  uuid: ^4.4.0
  path_provider: ^2.1.0
  path: ^1.9.0
```

---

### 3.2 语音识别 (ASR)：讯飞一句话识别

**选型理由：**

- 国内服务，网络延迟低
- 对蓝牙耳机通话音质（16kHz 单声道）支持好
- 一句话识别（非流式）集成简单，适合 MVP
- 免费额度充足（新用户 5 万次/天）

**备选方案：**
| 服务 | 优点 | 缺点 |
|------|------|------|
| 讯飞 | 国内网络好，蓝牙优化好 | 需要注册审核 |
| 阿里云 | 接入简单，文档好 | 免费额度较少 |
| Deepgram | 准确率高 | 海外服务，延迟高 |
| OpenAI Whisper API | 质量最好 | 价格贵，延迟高 |

---

### 3.3 大模型 (LLM)：DeepSeek API

**选型理由：**

- 兼容 OpenAI 格式，未来切换模型零成本
- 国内可直接访问，延迟低
- 价格极低（输入 0.5元/M tokens，输出 2元/M tokens）
- 上下文 128K，适合长对话

**API 兼容性：**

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

**支持的模型：**

- DeepSeek Chat / DeepSeek Reasoner
- OpenAI GPT-4o / GPT-4o-mini
- Anthropic Claude 3.5 Sonnet（通过 API 转换层）
- 阿里通义千问

---

### 3.4 语音合成 (TTS)：flutter_tts

**选型理由：**

- 调用系统 TTS 引擎，零成本
- Android 上支持中文（需安装 Google TTS 或使用系统引擎）
- 支持语速、音调调节
- 延迟低，适合实时对话

**升级路径（付费版）：**
| 服务 | 特点 | 价格 |
|------|------|------|
| 火山引擎 TTS | 自然人声，支持情感/角色 | 2 元/万次 |
| OpenAI TTS | 质量最高，多语言 | $0.015/1K chars |
| Azure TTS | 角色丰富，定制性强 | $0.015/1K chars |

---

### 3.5 本地存储：sqflite + drift

**为什么不用纯 sqflite：**

- sqflite 是底层 SQLite 封装
- drift 是类型安全的 ORM，支持编译时类型检查
- 接近 Room（Android）/ Core Data（iOS）的体验

**表结构概览（详见 data-model.md）：**

```dart
// drift 定义
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get systemPrompt => text().withDefault(const Constant(''))();
  TextColumn get model => text().withDefault(const Constant('deepseek-chat'))();
  RealColumn get temperature => real().withDefault(const Constant(0.7))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().references(Projects, #id)();
  TextColumn get role => text().check(role.isIn(['user', 'assistant']))();
  TextColumn get content => text()();
  DateTimeColumn get timestamp => dateTime()();
  TextColumn get audioPath => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
```

---

### 3.6 录音库：record

**选型理由：**

- Flutter 社区最活跃的录音库
- 支持 WAV、AAC、OPUS 等格式
- 支持自定义采样率（16kHz）
- 支持暂停/恢复

---

### 3.7 VAD：WebRTC VAD via FFI

**选型理由：**

- Google 开源，C 语言实现，性能极高
- 功耗极低，适合持续运行
- 延迟 < 100ms
- 通过 Flutter FFI 直接调用，无需 Platform Channel 开销

**集成方式：**

```dart
// 通过 dart:ffi 调用 WebRTC VAD
import 'dart:ffi' as ffi;

// 加载动态库
final DynamicLibrary _vadLib = Platform.isAndroid
    ? DynamicLibrary.open('libwebrtc_vad.so')
    : DynamicLibrary.process();

// 定义 C 函数签名
typedef VadCreateC = ffi.Pointer<ffi.Void> Function();
typedef VadCreateDart = ffi.Pointer<ffi.Void> Function();

final vadCreate = _vadLib
    .lookup<ffi.NativeFunction<VadCreateC>>('WebRtcVad_Create')
    .asFunction<VadCreateDart>();
```

**备选：Silero VAD**

- ONNX 模型，准确率更高
- 支持多种语言的语音检测
- 但模型体积较大（~1MB），功耗略高于 WebRTC VAD

---

### 3.8 SSE 解析：dio 流式响应

**为什么用 dio 而非 http 包：**

- dio 已是我们统一的 HTTP 客户端，避免多引入一个依赖
- dio 原生支持 `ResponseType.stream`，流式解析更简洁
- dio 支持拦截器，方便统一处理认证、日志、重试

```dart
import 'package:dio/dio.dart';

Stream<String> chatStream(String apiKey, List<Map<String, String>> messages) async* {
  final dio = Dio(BaseOptions(
    baseUrl: 'https://api.deepseek.com',
    headers: {
      'Authorization': 'Bearer $apiKey',
      'Content-Type': 'application/json',
      'Accept': 'text/event-stream',
    },
  ));

  final response = await dio.post<ResponseBody>(
    '/v1/chat/completions',
    options: Options(responseType: ResponseType.stream),
    data: {
      'model': 'deepseek-chat',
      'messages': messages,
      'stream': true,
    },
  );

  final stream = response.data!.stream.transform(utf8.decoder);
  String buffer = '';

  await for (final chunk in stream) {
    buffer += chunk;
    while (buffer.contains('\n')) {
      final lineEnd = buffer.indexOf('\n');
      final line = buffer.substring(0, lineEnd).trim();
      buffer = buffer.substring(lineEnd + 1);

      if (line.startsWith('data: ')) {
        final data = line.substring(6);
        if (data == '[DONE]') return;

        final json = jsonDecode(data);
        final content = json['choices']?[0]?['delta']?['content'];
        if (content != null) yield content;
      }
    }
  }
}
```

---

## 4. 开发环境要求

| 工具           | 版本    | 用途                       |
| -------------- | ------- | -------------------------- |
| Flutter SDK    | >= 3.24 | 跨平台框架                 |
| Dart SDK       | >= 3.0  | 语言                       |
| Android Studio | 最新    | Android SDK + 模拟器       |
| VS Code        | 最新    | 代码编辑器（Flutter 插件） |
| Git            | 最新    | 版本控制                   |
| NDK            | 最新    | 编译 WebRTC VAD C 库       |

---

## 5. 第三方服务账号清单

| 服务         | 用途           | 注册地址               | MVP 是否需要 |
| ------------ | -------------- | ---------------------- | ------------ |
| DeepSeek     | LLM API        | platform.deepseek.com  | ✅ 必需      |
| 讯飞开放平台 | ASR            | xfyun.cn               | ✅ 必需      |
| 火山引擎 TTS | 高级 TTS（V2） | console.volcengine.com | ❌ V2        |
| GitHub       | 代码托管       | github.com             | ✅ 推荐      |

---

## 6. 目标设备

| 设备             | 型号    | Android 版本 | 优先级             |
| ---------------- | ------- | ------------ | ------------------ |
| 红米 K40         | MIUI 14 | Android 13   | P0（主力开发机）   |
| 小米运动蓝牙耳机 | -       | -            | P0（主力测试耳机） |

**MIUI 特殊注意：**

- 需要引导用户关闭"耳机唤醒小爱同学"
- 需要引导用户设置省电白名单
- 需要引导用户开启自启动权限
- 需要引导用户锁定多任务卡片

---

## 7. 交互模式演进

| 版本 | 模式               | 说明                             |
| ---- | ------------------ | -------------------------------- |
| V0.1 | 按键触发           | 双击/单击耳机按键，跑通核心闭环  |
| V0.2 | VAD 免按键（实验） | WebRTC VAD 自动检测语音开始/结束 |
| V0.3 | 混合模式           | 默认 VAD，可切换按键，参数可调   |
| V1.0 | 智能混合           | 根据场景自动选择最佳模式         |

**VAD 参数（可配置）：**

| 参数         | 默认值    | 说明                             |
| ------------ | --------- | -------------------------------- |
| 最短语音时长 | 500ms     | 低于此时长视为噪声               |
| 静默超时     | 1500ms    | 不说话超过此时长认为一轮结束     |
| 灵敏度       | 2（中等） | WebRTC VAD 模式（0-3）           |
| 预录音缓冲   | 200ms     | 检测到语音后回溯录音，避免漏开头 |
