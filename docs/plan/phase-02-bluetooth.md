# Phase 2：蓝牙按键拦截

> 目标：实现蓝牙耳机按键触发录音，支持策略 A（MediaSession）+ 策略 B（无障碍服务）双保险。
> 预估时间：4-6 天
> **状态：⚠️ 核心拦截已实现，周边功能待完善**

---

## 2.1 策略 A：MediaSession 按键拦截

### 2.1.1 完善 MediaButtonEvent 处理

- [x] 识别 KEYCODE_HEADSETHOOK（单击）
- [x] ACTION_DOWN → 通知 Flutter 开始录音（当前为 Toggle 对话模式）
- [x] ACTION_UP → 通知 Flutter 停止录音（当前为 Toggle 对话模式）
- [x] 调用 `abortBroadcast()` 阻止事件传递

**行为变更（Phase 7）**: 单击/双击不再直接 Toggle 录音，而是 Toggle **对话模式**（进入/退出连续对话模式）。对话模式内由 VAD 自动管理录音开始/结束。

### 2.1.2 按键防抖处理

- [ ] 双击切换歌曲的间隔判断
- [ ] 设置 600ms 窗口
- [ ] 单击：Toggle 对话模式
- [ ] 双击：切换 Project（可选功能）

### 2.1.3 测试策略 A 成功率

- [ ] 在前台/后台/息屏三种状态下测试
- [ ] 记录成功率

---

## 2.2 策略 B：无障碍服务兜底

### 2.2.1 VoiceChatAccessibilityService.kt

- [x] 继承 AccessibilityService
- [x] 重写 `onKeyEvent()`
- [x] 拦截 KEYCODE_HEADSETHOOK 和 KEYCODE_MEDIA_PLAY_PAUSE

**文件**: [android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatAccessibilityService.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatAccessibilityService.kt)

### 2.2.2 配置无障碍服务

- [x] 创建 `res/xml/accessibility_service_config.xml`
- [x] 声明 `canRequestFilterKeyEvents="true"`
- [x] 注册到 AndroidManifest.xml

### 2.2.3 引导用户开启无障碍

- [ ] 检测无障碍服务是否启用
- [ ] 未启用时显示引导页，跳转到系统设置
- [ ] 解释权限用途（仅用于响应蓝牙按键）

### 2.2.4 策略切换逻辑

- [ ] 默认使用策略 A
- [ ] 检测到策略 A 失效（连续 3 次收不到按键）→ 提示开启策略 B
- [ ] 提供设置开关手动切换策略

---

## 2.3 录音与按键串联

### 2.3.1 录音逻辑（Phase 7 变更）

- [x] 按键按下 → Toggle 对话模式（进入/退出）
- [x] 对话模式内：VAD 检测人声 → 自动开始录音
- [x] VAD 检测静音超时 → 自动停止录音 → ASR
- [x] 输出格式：PCM 16bit 通过 EventChannel 实时推送（AecAudioRecorder）

**AecAudioRecorder**: 原生 Kotlin 层创建，使用 `VOICE_COMMUNICATION` 音频源，通过 EventChannel 实时推送 PCM 帧给 Flutter VAD。

**文件**: [android/app/src/main/kotlin/com/zlj/voicechat_app/AecAudioRecorder.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/AecAudioRecorder.kt)

### 2.3.2 录音文件管理

- [x] 对话模式下：音频流通过 EventChannel 实时推送到 Flutter（非文件方式）
- [x] 预录音缓冲：300ms 环形缓冲区（避免漏掉开头）
- [x] 录音完成后通过 ASR Stream 直接识别

---

## 完成标志

戴上蓝牙耳机 → 按一下 → 进入对话模式（VAD 监听中）→ 说话 → VAD 自动录音 → ASR → AI 回答并朗读 → 再次按一下 → 退出对话模式

---

## 常见问题

| 问题 | 解决 |
|------|------|
| 按键被小爱同学抢占 | 引导用户关闭"耳机唤醒小爱" |
| 无障碍服务无法开启 | 检查 AndroidManifest.xml 权限声明 |
| 录音文件格式不对 | AecAudioRecorder 使用 PCM 16bit 通过 EventChannel 推送 |
| 录音有杂音 | 使用 `VOICE_COMMUNICATION` 音频源 + AEC/NS |
| SilentAudioPlayer 持续写静音干扰录音 | 只写一帧静音后 300ms pause，AudioTrack 保持打开但不输出 |
