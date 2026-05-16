# Phase 2：蓝牙按键拦截

> 目标：实现蓝牙耳机按键触发录音，支持策略 A（MediaSession）+ 策略 B（无障碍服务）双保险。
> 预估时间：4-6 天
> **状态：⚠️ 骨架完成，需完善**

---

## 2.1 策略 A：MediaSession 按键拦截

### 2.1.1 完善 MediaButtonEvent 处理

- [ ] 识别 KEYCODE_HEADSETHOOK（单击/双击）
- [ ] ACTION_DOWN → 通知 Flutter 开始录音
- [ ] ACTION_UP → 通知 Flutter 停止录音
- [ ] 调用 `abortBroadcast()` 阻止事件传递

### 2.1.2 按键防抖处理

- [ ] 双击切换歌曲的间隔通常是 300-500ms
- [ ] 设置 600ms 窗口，窗口内第二次按下视为"双击"
- [ ] 单击：按下开始录音，松开停止
- [ ] 双击：切换 Project（可选功能）

### 2.1.3 测试策略 A 成功率

- [ ] 在前台/后台/息屏三种状态下测试
- [ ] 记录成功率，如果低于 80% 启用策略 B

---

## 2.2 策略 B：无障碍服务兜底

### 2.2.1 创建 VoiceChatAccessibilityService.kt

- [x] 继承 AccessibilityService
- [x] 重写 `onKeyEvent()`
- [ ] 拦截 KEYCODE_HEADSETHOOK 和 KEYCODE_MEDIA_PLAY_PAUSE

### 2.2.2 配置无障碍服务

- [ ] 创建 `res/xml/accessibility_service_config.xml`
- [ ] 声明 `canRequestFilterKeyEvents="true"`
- [ ] 注册到 AndroidManifest.xml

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

### 2.3.1 实现录音逻辑

- [ ] 按键按下 → Service 中启动录音（record 库）
- [ ] 按键松开 → 停止录音 → 获取文件路径
- [ ] 输出格式：WAV, 16kHz, 单声道

### 2.3.2 录音文件管理

- [ ] 暂存到 `getCacheDir()`
- [ ] 文件名：`recording_${timestamp}.wav`
- [ ] 录音完成后通过 EventChannel 发送路径给 Flutter

---

## 完成标志

戴上蓝牙耳机 → 按一下 → 开始录音（通知栏显示）→ 松开 → 录音文件生成

---

## 常见问题

| 问题 | 解决 |
|------|------|
| 按键被小爱同学抢占 | 引导用户关闭"耳机唤醒小爱" |
| 无障碍服务无法开启 | 检查 AndroidManifest.xml 权限声明 |
| 录音文件格式不对 | 确保 record 库配置为 WAV, 16kHz, 单声道 |
| 录音有杂音 | 检查音频焦点是否正确获取 |