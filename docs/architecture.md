# 架构设计文档 — VoiceChat App

## 1. 整体架构分层

```
┌─────────────────────────────────────────────────────┐
│                    UI 层 (Flutter)                   │
│  ┌──────────┐  ┌──────────┐  ┌──────────────────┐   │
│  │ ChatScreen│  │ProjectList│  │  SettingsScreen  │   │
│  └────┬─────┘  └────┬─────┘  └────────┬─────────┘   │
│       │              │                  │             │
│  ┌────▼──────────────▼──────────────────▼─────────┐  │
│  │         go_router (声明式路由)                    │  │
│  └────────────────────┬───────────────────────────┘  │
├───────────────────────┼─────────────────────────────┤
│              状态管理层 (MVVM ViewModel)              │
│  ┌────────────────────┴───────────────────────────┐  │
│  │  Providers: ChatProvider / RecordingProvider    │  │
│  │             ProjectProvider / SettingsProvider  │  │
│  │  职责: 管理 UI 状态，调用 Repositories/DAOs      │  │
│  │  约束: 不直接调用 Services                       │  │
│  └────────────────────┬───────────────────────────┘  │
├───────────────────────┼─────────────────────────────┤
│              业务逻辑层 (Repository + Service)        │
│  ┌──────────────┐  ┌─────────────────────────────┐  │
│  │  Services    │  │  Repositories               │  │
│  │  ├─ASRService│  │  ├─ChatRepository           │  │
│  │  ├─LLMService│  │  ├─ProjectRepository        │  │
│  │  ├─TTSService│  │  └─SettingsRepository       │  │
│  │  └─AudioService│ │                             │  │
│  │  职责: 封装外部 API│  职责: 聚合 Services，转换数据 │  │
│  │  返回原始数据    │  对外暴露干净领域模型          │  │
│  └───────┬──────┘  └─────────────┬───────────────┘  │
│          │                        │                  │
├──────────┼────────────────────────┼──────────────────┤
│          │      数据层 (drift)     │                  │
│          │  ┌────────────────────┴──────────┐        │
│          │  │  DAOs: ProjectDao / MessageDao │        │
│          │  │  职责: 封装数据库操作            │        │
│          │  └───────────────────────────────┘        │
├──────────┼───────────────────────────────────────────┤
│  原生层 (Android Kotlin)                              │
│  ┌────────────────┐  ┌──────────────────────────┐    │
│  │VoiceChatService  │ │VoiceChatMediaSession      │    │
│  │(Foreground)      │ │(MediaButton)              │    │
│  └────────────────┘  └──────────────────────────┘    │
│  ┌────────────────────────────────────────────────┐   │
│  │VoiceChatAccessibilityService (兜底方案)         │   │
│  └────────────────────────────────────────────────┘   │
├─────────────────────────────────────────────────────┤
│                  FFI 层 (C/C++)                      │
│  ┌────────────────────────────────────────────────┐  │
│  │         WebRTC VAD (libwebrtc_vad.so)           │  │
│  └────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────┘
```

---

## 2. 核心数据流

### 2.1 语音对话流程（核心链路）

```
用户按蓝牙耳机键
       │
       ▼
┌──────────────────┐
│ VoiceChatMediaSession │  ← Kotlin，策略 A：MediaSession
│ onMediaButtonEvent()  │     拦截 KEYCODE_HEADSETHOOK
└────────┬─────────┘
         │ 通过 EventChannel 通知 Flutter
         ▼
┌──────────────────┐
│ RecordingProvider │  ← Flutter，管理录音状态
│ startRecording()  │
└────────┬─────────┘
         │ 通过 MethodChannel 调用原生
         ▼
┌──────────────────┐
│ VoiceChatService  │  ← Kotlin，前台 Service
│ (持有 WakeLock)   │     启动录音（record 库）
└────────┬─────────┘
         │
   用户松开按键
         │
         ▼
┌──────────────────┐
│ 录音完成 → 获取音频文件路径  │
└────────┬─────────┘
         │ 通过 EventChannel 发送路径
         ▼
┌──────────────────┐
│ ASRService        │  ← Dart，调用讯飞 API
│ recognizeSpeech() │     返回原始识别结果
└────────┬─────────┘
         │ 原始数据
         ▼
┌──────────────────┐
│ ChatRepository    │  ← Dart，转换数据，组装请求
│ buildChatRequest()│     查询历史消息（通过 MessageDao）
└────────┬─────────┘
         │ 干净请求模型
         ▼
┌──────────────────┐
│ LLMService        │  ← Dart，调用 DeepSeek API
│ chatStream()      │     携带 System Prompt + 历史
│ (SSE 流式)        │
└────────┬─────────┘
         │ Stream<String> 逐 token
         ▼
┌──────────────────┐
│ ChatProvider      │  ← 逐字追加到状态，同时存入数据库
│ 通过 MessageDao   │
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│ ChatScreen 逐字显示  │  ← Flutter UI
└────────┬─────────┘
         │
   回复完成
         │
         ▼
┌──────────────────┐
│ TTSService        │  ← Dart，调用 flutter_tts
│ speak()           │     从耳机出声
└──────────────────┘
```

### 2.2 VAD 免按键流程（V0.2）

```
用户自然说话
       │
       ▼
┌──────────────────┐
│ WebRTC VAD (FFI)  │  ← C 库，通过 dart:ffi 调用
│ 持续检测音频流    │     判断"是否有人声"
└────────┬─────────┘
         │
   检测到人声开始
         │
         ▼
┌──────────────────┐
│ 启动录音（含预缓冲）│  ← 回溯 200ms 避免漏开头
│ 通知 UI：正在聆听  │
└────────┬─────────┘
         │
   用户停止说话
         │
         ▼
┌──────────────────┐
│ 静默超时（1.5s）   │
│ 停止录音 → ASR    │
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│ LLM → TTS → 朗读  │  ← 同按键模式后续流程
└──────────────────┘
```

### 2.3 Project 切换流程

```
用户创建 Project
       │
       ▼
┌──────────────────┐
│ ProjectFormScreen │  ← Flutter，输入名称 + System Prompt
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│ ProjectProvider   │  ← 调用 ProjectRepository
│ createProject()   │
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│ ProjectRepository │  ← 业务逻辑层：校验 + 转换
│ create()          │     调用 ProjectDao.insert()
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│ ProjectDao        │  ← drift DAO
│ insert()          │     INSERT INTO projects
└────────┬─────────┘
         │
         ▼
┌──────────────────┐
│ ProjectProvider   │  ← 刷新列表
│ refreshProjects() │     通过 ProjectRepository 查询
└────────┬─────────┘
         │
   用户点击进入
         │
         ▼
┌──────────────────┐
│ ChatScreen 加载    │  ← 查询该 Project 的历史消息
│ ChatProvider      │     调用 ChatRepository.getMessages()
│ loadMessages()    │
└──────────────────┘
```

---

## 3. 组件树

```
VoiceChatApp
└── MaterialApp.router (go_router)
    └── StatefulShellRoute
        ├── ChatTab
        │   └── ChatScreen
        │       ├── ProjectSelector (顶部，显示当前 Project)
        │       ├── MessageList
        │       │   └── ChatBubble[] (用户 / AI 消息)
        │       ├── RecordingIndicator (录音状态指示)
        │       └── TextInput (备用文字输入)
        ├── ProjectTab
        │   └── ProjectListScreen
        │       ├── ProjectCard[] (列表)
        │       └── FAB (新建按钮)
        └── SettingsTab
            └── SettingsScreen
                ├── APIKeyInput (DeepSeek API Key)
                ├── InteractionModeSelector (按键/VAD/智能)
                ├── VADSettings (灵敏度、超时等)
                ├── TTSSelector (TTS 引擎选择)
                └── BatteryWhitelistGuide (白名单引导)
```

---

## 4. 原生模块设计

### 4.1 VoiceChatService (前台 Service)

```kotlin
// android/app/src/main/kotlin/com/yourcompany/voicechat_app/VoiceChatService.kt

class VoiceChatService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null
    private var mediaSession: VoiceChatMediaSession? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        mediaSession = VoiceChatMediaSession(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, buildNotification())
        acquireWakeLock()
        mediaSession?.activate()
        return START_STICKY
    }

    override fun onDestroy() {
        mediaSession?.deactivate()
        releaseWakeLock()
        super.onDestroy()
    }

    private fun acquireWakeLock() {
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "VoiceChat::RecordingLock"
        )
        wakeLock?.acquire(10 * 60 * 1000L) // 最多10分钟
    }
}
```

### 4.2 VoiceChatMediaSession (策略 A)

```kotlin
// android/app/src/main/kotlin/com/yourcompany/voicechat_app/VoiceChatMediaSession.kt

class VoiceChatMediaSession(private val context: Context) {
    private val mediaSession = MediaSessionCompat(context, "VoiceChat")
    private val eventChannel = EventChannel(
        (context as MainActivity).flutterEngine?.dartExecutor?.binaryMessenger,
        "com.yourcompany.voicechat/mediabutton"
    )

    init {
        mediaSession.setFlags(
            MediaSessionCompat.FLAG_HANDLES_MEDIA_BUTTONS or
            MediaSessionCompat.FLAG_HANDLES_TRANSPORT_CONTROLS
        )

        mediaSession.setCallback(object : MediaSessionCompat.Callback() {
            override fun onMediaButtonEvent(mediaButtonEvent: Intent?): Boolean {
                val keyEvent = mediaButtonEvent?.getParcelableExtra<KeyEvent>(Intent.EXTRA_KEY_EVENT)
                keyEvent?.let { handleKeyEvent(it) }
                return true // 已处理
            }
        })
    }

    fun activate() {
        mediaSession.isActive = true
        // 请求音频焦点
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audioManager.requestAudioFocus(
            null, AudioManager.STREAM_MUSIC,
            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
        )
    }

    private fun handleKeyEvent(event: KeyEvent) {
        when (event.keyCode) {
            KeyEvent.KEYCODE_HEADSETHOOK -> {
                when (event.action) {
                    KeyEvent.ACTION_DOWN -> sendEvent("onButtonDown")
                    KeyEvent.ACTION_UP -> sendEvent("onButtonUp")
                }
            }
        }
    }

    private fun sendEvent(event: String) {
        // 通过 EventChannel 发送给 Flutter
    }
}
```

### 4.3 VoiceChatAccessibilityService (策略 B)

```kotlin
// android/app/src/main/kotlin/com/yourcompany/voicechat_app/VoiceChatAccessibilityService.kt

class VoiceChatAccessibilityService : AccessibilityService() {

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // 不需要处理 AccessibilityEvent
    }

    override fun onInterrupt() {
        // 服务被中断
    }

    override fun onKeyEvent(event: KeyEvent): Boolean {
        when (event.keyCode) {
            KeyEvent.KEYCODE_HEADSETHOOK,
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> {
                when (event.action) {
                    KeyEvent.ACTION_DOWN -> sendEvent("onButtonDown")
                    KeyEvent.ACTION_UP -> sendEvent("onButtonUp")
                }
                return true // 拦截事件
            }
        }
        return super.onKeyEvent(event)
    }

    private fun sendEvent(event: String) {
        // 通过 EventChannel 发送给 Flutter
    }
}
```

---

## 5. 状态管理设计

MVP 阶段使用 **Provider** 管理全局状态：

```dart
// 全局 Provider 结构
MultiProvider(
  providers: [
    ChangeNotifierProvider(create: (_) => ProjectProvider()),
    ChangeNotifierProvider(create: (_) => ChatProvider()),
    ChangeNotifierProvider(create: (_) => RecordingProvider()),
    ChangeNotifierProvider(create: (_) => SettingsProvider()),
    ChangeNotifierProvider(create: (_) => VoiceChatServiceProvider()),
  ],
  child: const VoiceChatApp(),
)
```

**Provider 划分：**

| Provider                 | 管理内容                          | 使用组件                       |
| ------------------------ | --------------------------------- | ------------------------------ |
| ProjectProvider          | 当前 Project、Project 列表        | ChatScreen, ProjectListScreen  |
| ChatProvider             | 消息列表、流式状态、发送消息      | ChatScreen                     |
| RecordingProvider        | 录音状态、音频文件路径            | ChatScreen, RecordingIndicator |
| SettingsProvider         | API Key、模型、TTS 设置、交互模式 | SettingsScreen                 |
| VoiceChatServiceProvider | Service 状态、蓝牙按键事件        | 全局                           |

---

## 6. FFI 层设计（WebRTC VAD）

```dart
// lib/services/vad_service.dart

import 'dart:ffi' as ffi;
import 'dart:io';

class VadService {
  late final ffi.DynamicLibrary _lib;
  late final ffi.Pointer<ffi.Void> _vadInst;

  VadService() {
    _lib = Platform.isAndroid
        ? ffi.DynamicLibrary.open('libwebrtc_vad.so')
        : ffi.DynamicLibrary.process();

    _vadInst = _vadCreate();
    _vadInit();
  }

  // C 函数绑定
  late final _vadCreate = _lib
      .lookup<ffi.NativeFunction<ffi.Pointer<ffi.Void> Function()>>('WebRtcVad_Create')
      .asFunction<ffi.Pointer<ffi.Void> Function()>();

  late final _vadInit = _lib
      .lookup<ffi.NativeFunction<ffi.Int Function(ffi.Pointer<ffi.Void>)>>('WebRtcVad_Init')
      .asFunction<int Function(ffi.Pointer<ffi.Void>)>();

  late final _vadSetMode = _lib
      .lookup<ffi.NativeFunction<ffi.Int Function(ffi.Pointer<ffi.Void>, ffi.Int)>>('WebRtcVad_set_mode')
      .asFunction<int Function(ffi.Pointer<ffi.Void>, int)>();

  late final _vadProcess = _lib
      .lookup<ffi.NativeFunction<ffi.Int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Int16>, ffi.Int, ffi.Int)>>('WebRtcVad_Process')
      .asFunction<int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Int16>, int, int)>();

  /// 设置 VAD 模式（0-3，越严格越不容易误触发）
  void setMode(int mode) {
    _vadSetMode(_vadInst, mode);
  }

  /// 处理一帧音频，返回是否有人声
  bool process(List<int> audioFrame, int sampleRate) {
    // 将 Dart List 转为 C 数组
    final framePointer = ffi.calloc<ffi.Int16>(audioFrame.length);
    for (var i = 0; i < audioFrame.length; i++) {
      framePointer[i] = audioFrame[i];
    }

    final result = _vadProcess(_vadInst, framePointer, audioFrame.length, sampleRate);

    ffi.calloc.free(framePointer);

    return result == 1; // 1 表示有人声
  }

  void dispose() {
    // 释放 VAD 实例
  }
}
```

---

## 7. 错误处理策略

| 错误场景           | 处理方式                      | 用户提示                             |
| ------------------ | ----------------------------- | ------------------------------------ |
| 录音失败           | 重试 1 次，失败后提示         | "录音失败，请检查麦克风权限"         |
| ASR 识别失败       | 提示用户重试                  | "语音识别失败，请重试或输入文字"     |
| LLM API 超时       | 重试 1 次，超时 30s           | "AI 响应超时，请重试"                |
| LLM API Key 无效   | 跳转到设置页                  | "API Key 无效，请在设置中更新"       |
| TTS 播放失败       | 静默降级，只显示文字          | 无提示                               |
| 网络断开           | 检测网络状态，提示            | "网络连接已断开"                     |
| 蓝牙按键被抢占     | 检测并提示开启策略 B          | "检测到按键冲突，建议开启无障碍模式" |
| Service 被系统杀死 | 自动重启 + 提示用户设置白名单 | "语音助手被系统中断，请检查省电设置" |
| drift 读写失败     | 捕获异常，提示重启            | "数据存储异常，请重启 App"           |
