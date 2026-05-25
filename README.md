# VoiceChat App

一款配合普通蓝牙耳机使用的 AI 语音聊天 Android 应用。核心体验是**息屏语音交互** — 用几十元的普通蓝牙耳机，实现类似智能 AI 耳机的语音助手体验。

> GitHub：https://github.com/maddemon/voicechat

---

## ⚠️ 项目状态：已停止维护

**这个项目不再维护。** 我不会再添加新功能、修复 Bug 或合并 PR。代码保留在此供参考，但请自行承担使用风险。

**禁止商用。** 本项目代码仅供个人学习、研究用途，未经授权不得用于任何商业目的。

---

## 功能列表

### 语音对话

- **端侧语音活动检测 (VAD)**：基于 Silero VAD 模型，实时检测用户是否在说话
  - **动态静音超时**：根据能量趋势（上升/衰减幅度）、说话时长、用户说话风格（短促型/长篇型），自适应调整静音判定超时（0.5~5.0 秒）
  - **自适应灵敏度**：持续追踪环境噪声底噪，安静环境自动提高灵敏度、嘈杂环境自动降低灵敏度，30 秒周期自动校准
  - **TTS 打断模式**：AI 播报期间自动切换为高灵敏度 VAD 模式，确保用户打断指令能被准确捕获
- **端侧离线语音识别 (ASR)**：基于 SherpaOnnx + SenseVoice 模型，支持中文/英文/日语/韩语/粤语，完全离线运行
- **在线 ASR 备选**：集成讯飞一句话识别 API 作为在线备选方案
- **TTS 语音合成**：Android 原生 TextToSpeech 引擎，支持流式分段朗读和语速动态调节
- **Barge-in 打断机制**：TTS 播放期间持续监听，用户可随时打断 AI 并开始新对话
- **AEC 回声消除**：原生 VOICE_COMMUNICATION 音频源 + AcousticEchoCanceler + NoiseSuppressor，减少回声干扰
- **蓝牙耳机按键控制**：通过 MediaSession 拦截蓝牙耳机按键（KEYCODE_HEADSETHOOK），一键开始/结束对话
- **息屏保活**：前台 Service + WakeLock，锁屏状态也能持续语音对话
- **状态机驱动**：六态对话状态机（idle → listening → recording → processing → speaking → confirmingBargeIn），严格的状态转换校验

### LLM 对话

- **流式对话**：SSE 流式响应，逐 token 实时输出
- **推理过程展示**：支持 DeepSeek-R1 等模型的 `<think>` reasoning 内容提取与折叠展示
- **多模型支持**：内置 ModelRegistry，支持 DeepSeek V4 Flash/Pro、Kimi K2.6、GLM-5.1、Qwen Max、Doubao、GPT-5.5、Gemini 3.5 Flash 等模型，对话中可随时切换
- **多供应商配置**：可配置多个 LLM 提供商 API Key，自动匹配对应模型，兼容 OpenAI API 格式
- **多模态输入**：支持图片（拍照/相册）和文件附件，所选模型支持多模态时自动启用，消息以文本 + 图片/文件混合形式发送
- **上下文构建**：5 层上下文策略 — System Prompt → 文档内容 → 长期记忆 → 历史消息 (最近 20 条) → 当前用户消息
- **自动标题生成**：首条消息后通过 LLM 自动生成对话标题
- **自动摘要**：定期生成对话摘要

### 工具调用 (Function Calling)

LLM 可自主调用以下工具：

| 工具 | 说明 |
|------|------|
| `web_search` | 联网搜索 |
| `read_document` | 读取项目文档 |
| `create_document` | 创建新文档 |
| `update_document` | 修改文档 |
| `list_documents` | 列出所有文档 |
| `summarize_to_document` | 整理总结到文档 |
| `search_memory` | 搜索长期记忆 |
| `add_to_favorites` | 添加到收藏 |
| `add_to_memory` | 添加到记忆 |
| `ask_question` | 向用户提问（多选项） |

### 语音指令

支持中文语音指令（最长 15 字识别）：

- "新话题" / "新建对话" — 创建新对话
- "语速快点" / "语速慢点" — 调节 TTS 语速
- "停止朗读" / "别说了" — 停止当前播报
- "接着说" / "继续" — 恢复朗读最后一条 AI 回复
- "切换到 X" — 切换 Project 场景

### 长期记忆

- **自动记忆提取**：每 5 轮对话自动提取关键信息（事实/偏好/洞察/总结）
- **向量语义搜索**：通过 Embedding 服务生成向量嵌入，支持语义相似度搜索
- **关键词搜索**：作为向量搜索的降级方案
- **记忆衰减**：超过 30 天未访问的记忆自动降低重要性
- **记忆管理界面**：支持按类型/项目过滤、搜索、编辑、删除

### 文档系统

- **文档 CRUD**：创建、读取、更新、删除 Markdown 文档
- **Diff 追踪**：记录文档变更历史，支持 Diff 对比查看
- **文档查看器**：内置 Markdown 渲染

### 场景模板

预设 6 种对话场景，每种配置专属的 System Prompt 和工具集：

| 场景 | 说明 |
|------|------|
| 创作 | 写小说、剧本、做计划 |
| 探索 | 日常问答、闲聊 |
| 学习 | 学习辅导、知识问答 |
| 编程 | 代码编写、调试、解释 |
| 翻译 | 多语言翻译 |
| 角色扮演 | 角色扮演对话 |

### 项目 (Project) 管理

- 创建/删除/更新 Project，每个 Project 可独立配置 System Prompt、模型、温度和场景类型
- 支持跨对话的全局摘要
- 文档关联管理

### 其他功能

- **无语义过滤**：自动过滤录音中的填充词（嗯、啊）、生理噪音（咳嗽）和重复内容
- **收藏系统**：收藏对话内容，支持按项目过滤和搜索
- **媒体附件**：支持图片和文件附件
- **深色模式**：Material 3 明暗主题自适应
- **响应式布局**：小屏 Drawer / 大屏常驻侧边栏

---

## 🤖 关于代码

本项目**全部代码由大模型生成**，人均零行手写。参与编写的主要模型：

- **GLM-5.1**
- **DeepSeek V4 Flash / V4 Pro**
- **Qwen 3.6 Plus**
- **Kimi K2.6**

---

## 技术栈

| 领域 | 技术 |
|------|------|
| 跨平台框架 | Flutter |
| 状态管理 | Provider |
| 路由 | go_router |
| HTTP 客户端 | dio |
| 数据库 | Drift (SQLite) |
| 依赖注入 | get_it |
| 语音识别 | SherpaOnnx (SenseVoice 端侧离线) |
| 语音活动检测 | Silero VAD |
| 语音合成 | Android 原生 TextToSpeech |
| LLM | DeepSeek API (OpenAI 兼容格式) |

---

## 快速开始

```bash
flutter pub get
flutter run
```

> 首次运行会自动从 APK assets 解压 ASR 模型文件。

---

## License

本项目仅供个人学习、研究使用，**禁止商用**。详情见项目状态声明。
