# Phase 1：原生模块 — 前台 Service + MediaSession

> 目标：实现能在后台存活的前台 Service，并创建 MediaSession 准备拦截按键。
> 预估时间：4-6 天
> **状态：⚠️ 骨架完成，需完善**

---

## 1.1 前台 Service（Kotlin）

### 1.1.1 创建 VoiceChatService.kt

- [x] 继承 Service，实现 `onStartCommand()` 返回 `START_STICKY`
- [ ] 实现 `startForeground()` 创建通知栏通道（NotificationChannel）
- [ ] 通知显示"语音助手运行中" + 停止按钮

### 1.1.2 注册 Service 到 AndroidManifest.xml

- [ ] `foregroundServiceType="microphone"`
- [ ] `exported="false"`

### 1.1.3 实现 Service 生命周期管理

- [ ] App 启动时绑定 Service
- [ ] 录音时保持 Service 运行
- [ ] 空闲 5 分钟后自动停止 Service

### 1.1.4 获取 WakeLock

- [ ] `PowerManager.PARTIAL_WAKE_LOCK`
- [ ] 录音期间保持 CPU 不休眠
- [ ] 录音结束释放 WakeLock

---

## 1.2 MediaSession 创建（Kotlin）

### 1.2.1 创建 VoiceChatMediaSession.kt

- [ ] 使用 MediaSessionCompat
- [ ] 设置 FLAG_HANDLES_MEDIA_BUTTONS
- [ ] 设置 Callback 处理 onMediaButtonEvent
- [ ] 返回 true 表示已处理事件

### 1.2.2 在 Service 中激活 MediaSession

- [ ] Service 启动时创建并 `setActive(true)`
- [ ] Service 停止时 `setActive(false)` 并释放

### 1.2.3 请求音频焦点

- [ ] `AudioManager.requestAudioFocus()`
- [ ] 使用 AUDIOFOCUS_GAIN_TRANSIENT
- [ ] 失去焦点时暂停录音

---

## 1.3 Flutter 层对接

### 1.3.1 创建 MethodChannel

- [ ] `const platform = MethodChannel('com.zlj.voicechat/service')`
- [ ] 暴露 `startService()` / `stopService()` 方法

### 1.3.2 创建 EventChannel

- [ ] 接收 Service 状态事件
- [ ] 接收 MediaButton 事件

### 1.3.3 Provider 状态管理

- [ ] VoiceChatServiceProvider 管理 Service 状态
- [ ] RecordingProvider 管理录音状态（已存在骨架）

---

## 完成标志

App 启动 → 通知栏显示"语音助手运行中" → MediaSession 激活 → 能接收 MediaButton 事件

---

## 常见问题

| 问题                        | 解决                                                        |
| --------------------------- | ----------------------------------------------------------- |
| Android 14 前台服务权限被拒 | 在 AndroidManifest.xml 声明 `FOREGROUND_SERVICE_MICROPHONE` |
| MediaSession 收不到按键     | 确保请求了音频焦点，且 Service 在前台运行                   |
| EventChannel 收不到事件     | 检查 Channel 名称是否一致，确保在主线程发送事件             |
