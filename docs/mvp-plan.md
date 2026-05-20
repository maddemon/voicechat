# MVP 开发计划 — VoiceChat App

## 核心原则

**息屏语音交互是核心体验。** 演进路径：按键触发 → VAD 免按键 → 混合智能模式。

---

## 总体进度

| 阶段                                   | 内容                                  | 预估时间 | 当前状态       | 风险系数 |
| -------------------------------------- | ------------------------------------- | -------- | -------------- | -------- |
| [Phase 0](plan/phase-00-init.md)       | Flutter 项目初始化 + 基础 UI          | 2-3 天   | ✅ 基本完成     | 低       |
| [Phase 1](plan/phase-01-service.md)    | 原生模块：前台 Service + MediaSession | 4-6 天   | ✅ 已完成       | 低       |
| [Phase 2](plan/phase-02-bluetooth.md)  | 蓝牙按键拦截（策略 A + B）            | 4-6 天   | ⚠️ 核心拦截完成，防抖/引导/策略切换/录音串联待实现 | 中       |
| [Phase 3](plan/phase-03-voice-loop.md) | 录音 → ASR → LLM → TTS 链路           | 3-4 天   | ✅ **完成**     | 低       |
| [Phase 4](plan/phase-04-project.md)    | Project 系统                          | 2-3 天   | ✅ **完成**     | 低       |
| [Phase 5](plan/phase-05-background.md) | 息屏保活 + 白名单引导                 | 2-3 天   | ❌ 未开始       | 低       |
| [Phase 6](plan/phase-06-polish.md)     | 自测打磨（按键模式）                  | 5-7 天   | ❌ 未开始       | 中       |

**V0.1 总计：约 5-7 周（按键触发模式）**

**V0.2 追加：约 3-4 周（VAD 连续对话模式）**

| 阶段                            | 内容           | 预估时间 | 当前状态 | 风险系数                               |
| ------------------------------- | -------------- | -------- | -------- | -------------------------------------- |
| [Phase 7](plan/phase-07-vad.md) | VAD 连续对话模式（sherpa_onnx 端侧 VAD+ASR） | 2-3 周   | ⚠️ 核心代码已实现，待实机验证 | 中（sherpa_onnx 替代 NDK/FFI，风险降低） |

---

## 关键里程碑

```
Week 1:   Phase 0 ✅ — Flutter 项目初始化，能打字聊天（已实现）
Week 1+:  Phase 4 ✅ — Project 系统（创建/切换/文档上传/提示词编辑）
Week 2:   Phase 1 ✅ — 前台 Service + MediaSession（完整实现：通知栏、WakeLock、MediaSession、EventChannel）
Week 3-4:  Phase 2 ⚠️ — 蓝牙按键拦截（MediaSession 策略 A + AccessibilityService 策略 B 核心拦截已实现，防抖/引导/策略切换待完成）
Week 4-5:  Phase 3 ⚠️ — 核心语音闭环（LLM/TTS/ASR 已实现，修复了 API Key 传递断裂 bug）
Week 5-6:  Phase 4 ⚠️ — Project 系统已实现，修复了 Settings 持久化不完整问题
Week 6-7:  Phase 5 — 息屏保活
Week 8-9:  Phase 6 — 自测打磨，自己用爽（按键模式）

Week 8-11: V0.2 — 连续对话模式（sherpa_onnx VAD+ASR + 状态机 + Barge-in）
```

---

## 各 Phase 详细进度

| Phase | 内容 | 进度详情 |
|-------|------|----------|
| Phase 0 | Flutter 项目初始化 + 基础 UI | ✅ Drawer 导航、ChatScreen、ProjectListScreen、SettingsScreen 均完成 |
| Phase 1 | 前台 Service + MediaSession | ✅ VoiceChatService.kt（完整前台 Service + 通知栏 + WakeLock）、VoiceChatMediaSession.kt（MediaSession KEYCODE_HEADSETHOOK 拦截）、VoiceChatEventBus.kt（事件桥接）、MainActivity.kt（MethodChannel + EventChannel）、Flutter VoiceChatServiceProvider（状态管理）|
| Phase 2 | 蓝牙按键拦截 | ⚠️ VoiceChatMediaSession.kt（MediaSession 拦截 KEYCODE_HEADSETHOOK 已实现）、VoiceChatAccessibilityService.kt（KEYCODE_HEADSETHOOK + KEYCODE_MEDIA_PLAY_PAUSE 拦截已实现）；待完成：按键防抖（双击切换）、无障碍引导页、策略切换机制、录音串联 |
| Phase 3 | 语音闭环 | ✅ LLM (DeepSeek SSE 流式) 完成；✅ TTS (NativeTtsService.kt + MethodChannel，flutter_tts 已废弃)；✅ ASR (讯飞 API 接入链路)；✅ 录音→ASR→LLM→TTS 全链路打通。⚠️ 已修复：API Key 传递断裂 bug（SettingsProvider → ChatRepository 链路）|
| Phase 4 | Project 系统 | ✅ Project CRUD、ProjectDetailScreen、Drawer 列表均完成。✅ 已实现多层上下文摘要体系（Chat 增量摘要 + Project 全局摘要 + 按需文档注入）。✅ drift 数据库已集成（schemaVersion=4，含迁移逻辑）。⚠️ 已修复：Settings 持久化不完整（所有字段 JSON 序列化持久化）|
| Phase 5 | 息屏保活 | ❌ 未开始 |
| Phase 6 | 自测打磨 | ❌ 未开始 |
| Phase 7 | 连续对话模式 | ⚠️ 核心代码已实现：VoiceChatOrchestrator 状态机 ✅、sherpa_onnx 集成（Silero VAD + SenseVoice ASR）✅、模型网络下载 ✅、VAD→ASR→LLM→TTS 串联 ✅、Barge-in 打断 ✅、AEC 录音（VOICE_COMMUNICATION 音频源）✅、预录音缓冲（300ms 环形缓冲区）✅；待验证：实机运行稳定性、VAD 阈值调优、TTS 播放时 VAD 阈值动态调整 |

---

## 风险与缓解

| 风险                   | 概率 | 影响     | 缓解措施                                     |
| ---------------------- | ---- | -------- | -------------------------------------------- |
| 蓝牙按键被系统助手抢占 | 高   | **致命** | 策略 A + 策略 B 双保险，引导用户关闭小爱唤醒 |
| 息屏被杀后台           | 高   | 高       | Foreground Service + 白名单引导 + 多任务锁定 |
| 讯飞 ASR 免费额度用完  | 中   | 中       | 已集成 sherpa_onnx 端侧 ASR（SenseVoice），可完全离线替代 |
| DeepSeek API 不稳定    | 低   | 高       | 支持切换其他兼容 API                         |
| TTS 中文语音不自然     | 中   | 低       | MVP 使用系统 TTS，V2 可升级 Edge TTS         |
| 原生模块调试耗时超预期 | 高   | 高       | 预留缓冲时间，先验证核心链路                 |
| VAD 误触发/漏触发      | 中   | 高       | Silero VAD 准确率高，Barge-in 时动态调阈值；AEC 录音降低回声误触 |
| sherpa_onnx 实机兼容性 | 中   | 高       | 已用插件替代 NDK/FFI，降低编译风险；需实机验证 |

---

## 最近更新

- **2026-05-20**: Phase 7 核心代码实现完成（VoiceChatOrchestrator + sherpa_onnx VAD+ASR + AEC 录音 + Barge-in）
- **2026-05-18**: 项目评估报告完成，P0/P1/P2 改进已落地（依赖注入、单元测试、错误处理统一）
- **2026-05-15**: CODE_WIKI 初版完成
