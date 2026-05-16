# Phase 3：核心语音闭环

> 目标：跑通「录音 → ASR → LLM → TTS」完整链路。
> 预估时间：3-4 天
> **状态：⚠️ 部分完成（LLM ✅ / ASR ⚠️ / TTS ⚠️）**

---

## 3.1 ASR 集成

### 3.1.1 注册讯飞开放平台

- [ ] 创建应用，获取 AppID、API Key、API Secret
- [ ] 开通"一句话识别"服务
- [ ] 记录免费额度（每日 500 次）

### 3.1.2 实现 AsrService.dart

- [x] 封装讯飞一句话识别 REST API（框架完成）
- [x] 上传音频文件（base64），返回识别文字
- [x] 错误处理
- [ ] 修复 HMAC-SHA256 签名（当前为自定义实现，需换成 `dart:crypto` 标准库）

### 3.1.3 录音→ASR 自动串联

- [ ] 录音完成后自动调用 ASR
- [ ] 识别结果填入聊天输入框
- [ ] 识别中显示 loading 状态

---

## 3.2 LLM 集成

### 3.2.1 实现 LlmService.dart

- [x] 封装 DeepSeek Chat API（兼容 OpenAI 格式）
- [x] POST /chat/completions
- [x] 支持 stream: true（SSE 解析）

### 3.2.2 实现 SSE 流式解析

- [x] 使用 dio 的 Stream 响应
- [x] 逐 token 解析，实时更新 UI
- [x] 处理连接断开、格式错误等异常

### 3.2.3 ASR→LLM 自动串联

- [x] ASR 完成后自动调用 LLM（框架已串联）
- [x] 携带当前 Project 的 System Prompt
- [x] 携带最近 20 条历史消息作为上下文

### 3.2.4 流式 UI 更新

- [x] AI 回复逐字显示（打字机效果）
- [x] 流式完成前显示停止按钮
- [x] 支持手动停止生成

---

## 3.3 TTS 集成

### 3.3.1 集成 flutter_tts

- [ ] 添加 flutter_tts 依赖到 pubspec.yaml
- [ ] 配置 Android TTS 引擎
- [ ] 设置中文语言（zh-CN）
- [ ] 测试默认语音效果

### 3.3.2 实现 TtsService.dart

- [x] TtsService 骨架已创建
- [ ] `speak(text)` — 朗读文字（当前为 stub）
- [ ] `stop()` — 停止朗读（当前为 stub）
- [ ] 朗读状态回调（开始/完成/错误）

### 3.3.3 LLM→TTS 自动串联

- [ ] LLM 回复完成后自动调用 TTS
- [ ] 朗读时显示音频动画
- [ ] 支持点击气泡重新朗读

---

## 完成标志

按耳机键 → 说话 → 松开 → AI 回答并朗读

---

## 常见问题

| 问题 | 解决 |
|------|------|
| 讯飞 API 返回错误 | 检查 AppID/Key/Secret 是否正确，音频格式是否符合要求 |
| DeepSeek API 超时 | 设置 30s 超时，超时后提示用户重试 |
| SSE 解析错误 | 确保正确处理 `data: ` 前缀和 `[DONE]` 结束标记 |
| TTS 朗读卡顿 | 检查音频焦点，避免与录音冲突 |
| 蓝牙耳机不出声 | 检查音频路由，确保使用 HFP 协议 |