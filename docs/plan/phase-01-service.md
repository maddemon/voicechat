# Phase 1：原生模块 — 前台 Service + MediaSession

> 目标：实现能在后台存活的前台 Service，并创建 MediaSession 准备拦截按键。
> 预估时间：4-6 天
> **状态：✅ 已完成**

---

## 1.1 前台 Service（Kotlin）

### 1.1.1 VoiceChatService.kt

- [x] 继承 Service，实现 `onStartCommand()` 返回 `START_STICKY`
- [x] 实现 `startForeground()` 创建通知栏通道（NotificationChannel）
- [x] 通知显示"语音助手运行中" + 停止按钮
- [x] 空闲 5 分钟后自动停止 Service（通过 `stopSelf()` 实现）

**文件**: [android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatService.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatService.kt)

### 1.1.2 注册 Service 到 AndroidManifest.xml

- [x] `foregroundServiceType="microphone"`
- [x] `exported="false"`

### 1.1.3 Service 生命周期管理

- [x] App 启动时绑定 Service（通过 MethodChannel `startService`）
- [x] 录音时保持 Service 运行
- [x] 空闲时自动停止 Service

### 1.1.4 获取 WakeLock

- [x] `PowerManager.PARTIAL_WAKE_LOCK`
- [x] 录音期间保持 CPU 不休眠
- [x] 录音结束释放 WakeLock

---

## 1.2 MediaSession 创建（Kotlin）

### 1.2.1 VoiceChatMediaSession.kt

- [x] ~~使用 MediaSessionCompat~~ → 改用平台 `android.media.session.MediaSession`（`androidx.media:media` 高版本已移除 MediaSessionCompat）
- [x] 设置 `FLAG_HANDLES_MEDIA_BUTTONS`
- [x] 设置 Callback（onPlay/onPause）+ BroadcastReceiver（ACTION_MEDIA_BUTTON）
- [x] 返回 `true` / `abortBroadcast()` 表示已处理事件
- [x] `SilentAudioPlayer` 写一帧静音激活 MediaSession（解决无真实音频输出时系统不路由按键的问题）

**文件**: [android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatMediaSession.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatMediaSession.kt)

**已踩坑**: 蓝牙按键不路由到 MediaSession → 根因是无真实音频输出，系统不认为是活跃媒体播放器 → 解法：`SilentAudioPlayer` 写一帧静音激活 MediaSession，300ms 后 pause。

### 1.2.2 在 Service 中激活 MediaSession

- [x] Service 启动时创建并 `setActive(true)`
- [x] Service 停止时 `setActive(false)` 并释放

### 1.2.3 请求音频焦点

- [x] `AudioManager.requestAudioFocus()`
- [x] 使用 `AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK`（不抢焦点，避免录音器被夺走）
- [x] ~~失去焦点时暂停录音~~（当前由 VAD 模式管理，非按键模式）

**已踩坑**: 录音 ASR 识别为空 → 根因是 `AUDIOFOCUS_GAIN` 独占焦点，录音器被夺走焦点而停录 → 解法：改为 `AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK`。

---

## 1.3 Flutter 层对接

### 1.3.1 MethodChannel

- [x] `const platform = MethodChannel('com.zlj.voicechat/service')`
- [x] 暴露 `startService()` / `stopService()` 方法

### 1.3.2 EventChannel

- [x] 接收 Service 状态事件
- [x] 接收 MediaButton 事件（`onButtonDown` / `onButtonUp`）

### 1.3.3 Provider 状态管理

- [x] `VoiceChatServiceProvider` 管理 Service 状态和蓝牙按键事件
- [x] `RecordingProvider` 管理录音状态
- [x] `VoiceChatOrchestrator` 管理对话模式状态机（Phase 7 新增）

---

## 完成标志

✅ App 启动 → 前台 Service 运行 → 通知栏显示"语音助手运行中" → 蓝牙按键事件通过 EventChannel 传递到 Flutter → VoiceChatServiceProvider 接收到按键事件

---

## 常见问题

| 问题                                   | 解决                                             |
| -------------------------------------- | ------------------------------------------------ |
| `MissingForegroundServiceTypeException` | Android 14 需要声明前台服务类型，在 AndroidManifest.xml 添加 `foregroundServiceType` |
| 蓝牙按键不路由到 MediaSession          | 使用 SilentAudioPlayer 写一帧静音激活 MediaSession |
| 录音 ASR 识别为空                      | 音频焦点改为 `AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK` |
| `Notification.MediaStyle.setMediaSession()` 类型不匹配 | 改用 `NotificationCompat.MediaStyle` |
| `setShowActionsInCompactView(0)` 崩溃 | 通知无 Action 时索引越界，移除该调用 |
