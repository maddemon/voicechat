# Phase 5：息屏保活 + 蓝牙按键拦截实现

## 目标
确保 VoiceChat App 在息屏状态下能够持续运行，蓝牙/有线耳机按键能触发录音功能。

## 实际技术方案

采用 **MediaSessionCompat + SilentAudioPlayer** 标准方案（无需无障碍权限），辅以无障碍服务作为兜底。

### 方案 A（主方案）：MediaSessionCompat + 静音播放

**核心原理**：Android 系统只把媒体按键（播放/暂停/切歌）分发给"正在播放音频的媒体 App"。单纯设置 `PlaybackState.STATE_PLAYING` 不够，必须有真实的音频流输出。通过持续写入静音 PCM 数据，让系统认为 App 在播放音频，从而获得媒体按键路由。

**文件清单**：

| 文件 | 作用 |
|------|------|
| `VoiceChatService.kt` | 前台 Service，管理 MediaSession + SilentAudio + WakeLock |
| `VoiceChatMediaSession.kt` | MediaSessionCompat 封装，设置 Callback + PlaybackState + AudioFocus |
| `SilentAudioPlayer.kt` | 持续写入静音 PCM 数据，骗过系统获得媒体 App 身份 |
| `VoiceChatEventBus.kt` | 单例事件总线，向 Flutter EventChannel 发送按键事件 |
| `MainActivity.kt` | Flutter Activity，MethodChannel 控制 Service + EventChannel 接收事件 |
| `AndroidManifest.xml` | 注册 Service、权限声明 |

**权限**：
```xml
FOREGROUND_SERVICE
FOREGROUND_SERVICE_MICROPHONE
FOREGROUND_SERVICE_MEDIA_PLAYBACK  ← 关键
WAKE_LOCK
BLUETOOTH / BLUETOOTH_CONNECT
POST_NOTIFICATIONS
```

**按键流程**：
```
耳机按键 → Android 系统 → 路由到活跃的 MediaSession（因为我们"正在播放"）
→ MediaSessionCompat.Callback.onPlay/onSkipToNext/onMediaButtonEvent
→ VoiceChatEventBus.send("onButtonDown") → EventChannel → Flutter
→ VoiceChatServiceProvider._onButtonDown() → Toggle 录音
```

**交互模式**：双击 → 开始录音 → 再双击 → 结束录音 → AI 处理回复

### 方案 B（兜底）：无障碍服务

某些耳机（如 Xiaomi 触摸式蓝牙耳机）的触摸事件不走 Android 标准媒体键通道，MIUI 将其直接路由给小爱同学。无障碍服务通过监听 `com.miui.voiceassist` 的窗口事件来间接检测按键。

**文件**：`VoiceChatAccessibilityService.kt`

用户可自行选择是否开启无障碍（主方案已覆盖大多数场景）。

## 关键踩坑记录

1. **`PlaybackState.STATE_PLAYING` 不等于"系统认你是媒体 App"**：必须真正输出音频
2. **`SilentAudioPlayer`** 用 16kHz MONO PCM，`AudioAttributes.USAGE_MEDIA`，持续写入零值
3. **`FLAG_HANDLES_MEDIA_BUTTONS` 在 API 33 已废弃**，但保留不影响功能
4. **通知栏使用 `NotificationCompat.MediaStyle`** 绑定 sessionToken，让系统识别为媒体通知
5. **`repeatCount == 0` 过滤** 防止长按产生重复事件
6. **MIUI 对 Xiaomi 触摸耳机的特殊处理**：走 HFP 协议直发小爱，不经过 Android KeyEvent/MediaButton 系统

## 验证方法

```bash
# 检查静音音频是否在播放
adb shell dumpsys media.audio_flinger

# 监听按键事件日志
adb logcat -s MediaButton:d,SilentAudio:d
```

## 状态

✅ 已完成 — 标准方案支持蓝牙/有线耳机按键，无需无障碍权限
