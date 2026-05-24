# VoiceChat 全面优化 - 主计划

## 问题总览

| # | 问题 | 类别 | Phase | 改动量 |
|---|------|------|-------|--------|
| 1 | 首页空白时无 Start/Recent 内容 | UI 增强 | Phase 4 | 中 |
| 2 | 默认不是语音输入 | UI 修改 | Phase 3 | 中 |
| 3 | 顶部标题居中 + 右侧 + 按钮 | UI 修改 | Phase 1 | 小 |
| 4 | 语音输入未转文字 + 讯飞 ASR 配置 | 功能完善 | Phase 2 | 大 |
| 5 | 设置页左侧改为返回按钮 | 路由修复 | Phase 1 | 小 |
| 6 | 文本输入时长按文本区切换语音 | 交互增强 | Phase 3 | 小 |
| 7 | 语音波形效果 + 上划取消 | 交互增强 | Phase 3 | 大 |
| 8 | 蓝牙录音状态反馈 | 功能完善 | Phase 5 | 中 |
| 9 | 设置页全面扩展 | UI 增强 | Phase 2 | 中 |
| 10 | TTS 语速配置 | 设置扩展 | Phase 2 | 小 |

> 问题5（API Key 持久化）已在 Phase 2 的设置页重写中自然解决（initState 回显）。

---

## 子文档索引

| Phase | 文档 | 内容 | 依赖 |
|-------|------|------|------|
| **Phase 1** | [plan-phase1-ui-basics.md](../../docs/changes/plan-phase1-ui-basics.md) | AppBar 标题居中 + + 按钮、设置页返回按钮 | 无 |
| **Phase 2** | [plan-phase2-settings.md](../../docs/changes/plan-phase2-settings.md) | 设置页扩展（大模型/ASR/TTS）、AppSettings 模型扩展、ASR 凭证注入 | 无 |
| **Phase 3** | [plan-phase3-voice-input.md](../../docs/changes/plan-phase3-voice-input.md) | 默认语音模式、键盘切换、长按切语音、波形动画、上划取消 | 无 |
| **Phase 4** | [plan-phase4-welcome-page.md](../../docs/changes/plan-phase4-welcome-page.md) | 首页欢迎页（Start + Recent） | 无 |
| **Phase 5** | [plan-phase5-bluetooth.md](../../docs/changes/plan-phase5-bluetooth.md) | 蓝牙耳机录音状态提示 | 无 |

---

## 推荐执行顺序

```
Phase 1 (基础UI)
  ↓
Phase 2 (设置页扩展)
  ↓
Phase 3 (语音交互改造)
  ↓
Phase 4 (首页欢迎页)
  ↓
Phase 5 (蓝牙提示)
```

各 Phase 理论上互相独立，但按此顺序执行可减少上下文切换成本。

---

## 快速入口

- [Phase 1 详细计划](file:///d:/Repos/LLM/docs/changes/plan-phase1-ui-basics.md)
- [Phase 2 详细计划](file:///d:/Repos/LLM/docs/changes/plan-phase2-settings.md)
- [Phase 3 详细计划](file:///d:/Repos/LLM/docs/changes/plan-phase3-voice-input.md)
- [Phase 4 详细计划](file:///d:/Repos/LLM/docs/changes/plan-phase4-welcome-page.md)
- [Phase 5 详细计划](file:///d:/Repos/LLM/docs/changes/plan-phase5-bluetooth.md)