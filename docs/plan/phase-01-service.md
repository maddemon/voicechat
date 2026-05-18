# Phase 1：原生模块 — 前台 Service + MediaSession

> 目标：实现能在后台存活的前台 Service，并创建 MediaSession 准备拦截按键。
> 预估时间：4-6 天
> **状态：⚠️ 骨架完成，需完善**

---

## 1.1 前台 Service（Kotlin）

### 1.1.1 创建 VoiceChatService.kt

- [x] 继承 Service，实现 `onStartCommand()` 返回 `START_STICKY`
- [x] 实现 `startForeground()` 创建通知栏通道（NotificationChannel）
- [x] 通知显示"语音助手运行中" + 停止按钮
- [ ] 空闲 5 分钟后自动停止 Service

### 1.1.2 注册 Service 到 AndroidManifest.xml

- [x] `foregroundServiceType="microphone"`
- [x] `exported="false"`

### 1.1.3 实现 Service 生命周期管理

- [x] App 启动时绑定 Service（通过 MethodChannel startService）
- [x] 录音时保持 Service 运行
- [ ] 空闲 5 分钟后自动停止 Service

### 1.1.4 获取 WakeLock

- [x] `PowerManager.PARTIAL_WAKE_LOCK`
- [x] 录音期间保持 CPU 不休眠
- [x] 录音结束释放 WakeLock

---

## 1.2 MediaSession 创建（Kotlin）

### 1.2.1 创建 VoiceChatMediaSession.kt

- [x] ~~使用 MediaSessionCompat~~ → 改用平台 `android.media.session.MediaSession`（`androidx.media:media` 高版本已移除 MediaSessionCompat）
- [x] 设置 `FLAG_HANDLES_MEDIA_BUTTONS`
- [x] 设置 Callback（onPlay/onPause）+ BroadcastReceiver（ACTION_MEDIA_BUTTON）
- [x] 返回 `true` / `abortBroadcast()` 表示已处理事件

### 1.2.2 在 Service 中激活 MediaSession

- [x] Service 启动时创建并 `setActive(true)`
- [x] Service 停止时 `setActive(false)` 并释放

### 1.2.3 请求音频焦点

- [x] `AudioManager.requestAudioFocus()`
- [x] 使用 `AUDIOFOCUS_GAIN_TRANSIENT`
- [ ] 失去焦点时暂停录音

---

## 1.3 Flutter 层对接

### 1.3.1 创建 MethodChannel

- [x] `const platform = MethodChannel('com.zlj.voicechat/service')`
- [x] 暴露 `startService()` / `stopService()` 方法

### 1.3.2 创建 EventChannel

- [x] 接收 Service 状态事件
- [x] 接收 MediaButton 事件

### 1.3.3 Provider 状态管理

- [x] VoiceChatServiceProvider 管理 Service 状态
- [x] RecordingProvider 管理录音状态（已存在）