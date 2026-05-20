# Phase 3：核心语音闭环

> 目标：跑通「录音 → ASR → LLM → TTS」完整链路。
> 预估时间：3-4 天
> **状态：✅ 已完成**

---

## 3.1 ASR 集成

### 3.1.1 讯飞开放平台（在线 ASR，备选）

- [x] 封装讯飞一句话识别 REST API
- [x] 上传音频文件（base64），返回识别文字
- [x] 错误处理
- [x] HMAC-SHA256 签名使用 `dart:crypto` 标准库

**文件**: [lib/services/asr_service.dart](file:///d:/Repos/LLM/lib/services/asr_service.dart)

### 3.1.2 sherpa_onnx 端侧 ASR（主选，Phase 7 新增）

- [x] 集成 `sherpa_onnx: ^1.13.2`
- [x] SenseVoice 模型离线识别（中/英/日/韩/粤语）
- [x] 模型首次启动从 assets 解压（~130MB）
- [x] 中英混合准确率高（deepseek → deepseek）
- [x] 完全免费，无额度限制
- [x] 息屏无需网络可用

**文件**: [lib/services/sherpa_onnx_vad_asr_service.dart](file:///d:/Repos/LLM/lib/services/sherpa_onnx_vad_asr_service.dart)

### 3.1.3 录音→ASR 自动串联

- [x] 按键模式下：录音完成后自动调用 ASR（讯飞）
- [x] 对话模式下：VAD 检测语音端点后自动 ASR（sherpa_onnx）
- [x] 识别结果填入聊天输入框
- [x] 识别中显示 loading 状态

---

## 3.2 LLM 集成

### 3.2.1 LlmService.dart

- [x] 封装 DeepSeek Chat API（兼容 OpenAI 格式）
- [x] POST /chat/completions
- [x] 支持 stream: true（SSE 解析）
- [x] 支持 reasoning 内容提取（`<think>` 标签）

**文件**: [lib/services/llm_service.dart](file:///d:/Repos/LLM/lib/services/llm_service.dart)

### 3.2.2 SSE 流式解析

- [x] 使用 dio 的 Stream 响应
- [x] 逐 token 解析，实时更新 UI
- [x] 处理连接断开、格式错误等异常

### 3.2.3 ASR→LLM 自动串联

- [x] ASR 完成后自动调用 LLM
- [x] 携带当前 Project 的 System Prompt
- [x] 携带最近 N 条历史消息作为上下文（可配置，默认 20 条）
- [x] 支持 Chat 增量摘要 + Project 全局摘要 + 按需文档注入

### 3.2.4 流式 UI 更新

- [x] AI 回复逐字显示（打字机效果）
- [x] 流式完成前显示停止按钮
- [x] 支持手动停止生成
- [x] 支持 reasoning 内容单独显示（思考过程折叠）

---

## 3.3 TTS 集成

### 3.3.1 TTS 方案演进

| 阶段 | 方案 | 状态 |
|------|------|------|
| 初期 | flutter_tts | ❌ 废弃（Android 11+ 包可见性限制导致 not bound） |
| 当前 | NativeTtsService.kt + MethodChannel | ✅ 已完成 |
| V2 | Edge TTS / 讯飞语音合成 | ⏳ 计划中 |

### 3.3.2 NativeTtsService.kt

- [x] 原生 `android.speech.tts.TextToSpeech` + MethodChannel
- [x] `speak(text)` — 朗读文字
- [x] `stop()` — 停止朗读
- [x] 朗读状态回调（开始/完成/错误）
- [x] Manifest `<queries>` 声明解决包可见性

**文件**: [android/app/src/main/kotlin/com/zlj/voicechat_app/NativeTtsService.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/NativeTtsService.kt)

**已踩坑**: `flutter_tts` speak failed: not bound to TTS engine → 根因是 Android 11+ 包可见性限制，app 看不到 TTS 引擎 → 解法：改用原生 `TextToSpeech` + MethodChannel + Manifest `<queries>` 声明。

### 3.3.3 LLM→TTS 自动串联

- [x] LLM 回复完成后自动调用 TTS（过滤 markdown/特殊字符）
- [x] 朗读时显示音频动画
- [x] 支持点击气泡重新朗读
- [x] Barge-in 时自动停止 TTS

---

## 完成标志

✅ 按耳机键 → 说话 → 松开 → AI 回答并朗读（按键模式）
✅ 进入对话模式 → 说话 → VAD 自动检测 → AI 回答并朗读 → 可打断（对话模式）

---

## 常见问题

| 问题 | 解决 |
|------|------|
| 讯飞 API 返回错误 | 检查 AppID/Key/Secret 是否正确，音频格式是否符合要求 |
| DeepSeek API 超时 | 设置 30s 超时，超时后提示用户重试 |
| SSE 解析错误 | 确保正确处理 `data: ` 前缀和 `[DONE]` 结束标记 |
| TTS 朗读卡顿 | 检查音频焦点，避免与录音冲突 |
| 蓝牙耳机不出声 | 检查音频路由，确保使用 HFP 协议 |
| flutter_tts not bound | 改用 NativeTtsService.kt + MethodChannel |
| sherpa_onnx 模型加载失败 | 确保模型文件已放入 assets 并正确解压 |
