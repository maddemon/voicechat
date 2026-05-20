# VoiceChat App — Code Wiki

> 版本: 0.1.0+1 | 更新时间: 2026-05-20 | 平台: Flutter (Android)

---

## 目录

- [1. 项目概述](#1-项目概述)
- [2. 技术栈](#2-技术栈)
- [3. 项目结构总览](#3-项目结构总览)
- [4. 架构设计](#4-架构设计)
- [5. 启动流程与依赖注入](#5-启动流程与依赖注入)
- [6. 路由系统](#6-路由系统)
- [7. 领域模型层 (domain/models)](#7-领域模型层)
- [8. 数据库层 (database)](#8-数据库层)
- [9. 服务层 (services)](#9-服务层)
- [10. 仓库层 (repositories)](#10-仓库层)
- [11. 状态管理层 (providers)](#11-状态管理层)
- [12. UI 层 (screens + widgets)](#12-ui-层)
- [13. 工具层 (utils)](#13-工具层)
- [14. Android 原生层](#14-android-原生层)
- [15. 核心数据流](#15-核心数据流)
- [16. 配置文件](#16-配置文件)
- [17. 开发环境与运行](#17-开发环境与运行)
- [18. 当前实现状态](#18-当前实现状态)
- [19. 开发计划 (MVP Phases)](#19-开发计划)

---

## 1. 项目概述

VoiceChat 是一款配合普通蓝牙耳机使用的 AI 语音聊天 Android App。核心体验是**息屏语音交互**——用户通过蓝牙耳机按键触发录音，App 自动完成语音识别 (ASR)、大模型对话 (LLM) 和语音合成播报 (TTS)，全程无需掏出手机。

**产品定位**: 用几十元的普通蓝牙耳机替代 1200 元的豆包 AI 耳机的核心体验。

**演进路径**: 按键触发 (V0.1) → VAD 连续对话 (V0.2) → 智能混合模式 (V0.3+)

---

## 2. 技术栈

| 层面        | 选型                                | 版本       | 说明                    |
| ----------- | ----------------------------------- | ---------- | ----------------------- |
| 跨平台框架  | Flutter                             | 3.24+      | 底层控制力强            |
| 语言        | Dart                                | 3.x        |                         |
| 状态管理    | Provider                            | ^6.1.0     | ChangeNotifier 模式     |
| 路由        | go_router                           | ^14.0.0    | 声明式路由              |
| HTTP 客户端 | dio                                 | ^5.4.0     | 支持 SSE 流式响应       |
| 数据库      | drift                               | ^2.11.0    | SQLite ORM，schemaVersion=4 |
| 录音        | AecAudioRecorder (原生 Kotlin)      | -          | VOICE_COMMUNICATION + AEC |
| TTS         | NativeTtsService.kt + MethodChannel | -          | flutter_tts 已废弃      |
| VAD         | Silero VAD via sherpa_onnx          | ^1.13.2    | 端侧深度学习 VAD        |
| ASR         | SenseVoice via sherpa_onnx          | ^1.13.2    | 端侧离线 ASR            |
| LLM         | DeepSeek API (OpenAI 兼容)          | REST + SSE | 流式输出                |
| 本地存储    | shared_preferences                  | ^2.2.0     | API Key 持久化          |
| DI          | get_it                              | ^7.7.0     | 依赖注入                |

### 强制约束

根据项目规则 [AGENTS.md](file:///d:/Repos/LLM/AGENTS.md)，以下选型**禁止使用替代方案**：

- HTTP: 禁止 `http` 包，必须使用 `dio`
- 数据库: 禁止裸写 `sqflite`，必须使用 `drift`
- 路由: 禁止 `Navigator.push`，必须使用 `go_router`
- SSE 解析: 必须使用 `dio ResponseType.stream`

---

## 3. 项目结构总览

```
voicechat_app/
├── lib/                              # Dart 源代码
│   ├── main.dart                     # 应用入口 + Provider 注入
│   ├── app.dart                      # MaterialApp.router + go_router 配置
│   ├── injection.dart                # get_it 依赖注入配置
│   ├── data/                         # 数据层
│   │   ├── models/                   # API 原始响应模型
│   │   │   ├── search_result.dart
│   │   │   ├── tool_call.dart
│   │   │   └── xunfei_asr_response.dart
│   │   └── repositories/            # 仓库层
│   │       ├── chat_repository/
│   │       │   ├── chat_crud.dart
│   │       │   ├── chat_stream.dart
│   │       │   └── chat_summary.dart
│   │       ├── chat_repository.dart
│   │       └── project_repository.dart
│   ├── domain/                       # 领域层
│   │   └── models/                   # 干净领域模型
│   │       ├── chat.dart             # Chat 模型（v2 新增）
│   │       ├── message.dart
│   │       ├── project.dart
│   │       └── settings.dart
│   ├── database/                     # 数据库层 (drift)
│   │   ├── database.dart             # AppDatabase (schemaVersion=4)
│   │   ├── database.g.dart           # build_runner 生成
│   │   ├── tables.dart               # Projects / Chats / Messages
│   │   └── daos/
│   │       ├── chat_dao.dart
│   │       ├── message_dao.dart
│   │       └── project_dao.dart
│   ├── providers/                    # 状态管理 (ViewModel)
│   │   ├── chat_provider/
│   │   │   ├── chat_messages_mixin.dart
│   │   │   └── chat_streaming_mixin.dart
│   │   ├── chat_provider.dart
│   │   ├── project_provider.dart
│   │   ├── recording_provider.dart
│   │   ├── settings_provider.dart
│   │   ├── tts_provider.dart
│   │   ├── voice_chat_orchestrator.dart  # 对话模式状态机
│   │   └── voice_chat_service_provider.dart
│   ├── services/                     # 外部 API 封装
│   │   ├── aec_recorder_service.dart     # AEC 录音 MethodChannel
│   │   ├── asr_service.dart              # 讯飞 ASR
│   │   ├── llm_service.dart              # DeepSeek LLM
│   │   ├── prompt_polish_service.dart
│   │   ├── search_service.dart
│   │   ├── sherpa_onnx_model_manager.dart    # 模型管理
│   │   ├── sherpa_onnx_vad_asr_service.dart  # VAD+ASR 流水线
│   │   └── tts_service.dart              # TTS MethodChannel
│   ├── screens/                      # 页面 (View)
│   │   ├── chat/
│   │   │   ├── chat_app_bar.dart
│   │   │   ├── chat_composer.dart
│   │   │   ├── chat_message_list.dart
│   │   │   └── chat_streaming_mixin.dart
│   │   ├── settings/
│   │   │   ├── about_card.dart
│   │   │   ├── asr_config_card.dart
│   │   │   ├── deepseek_config_card.dart
│   │   │   ├── search_config_card.dart
│   │   │   ├── status_badge.dart
│   │   │   └── tts_config_card.dart
│   │   ├── chat_list_screen.dart
│   │   ├── chat_screen.dart
│   │   ├── project_detail_screen.dart
│   │   ├── project_list_screen.dart
│   │   └── settings_screen.dart
│   ├── widgets/                      # 复用组件
│   │   ├── project/
│   │   │   ├── chat_history_section.dart
│   │   │   ├── document_list_section.dart
│   │   │   ├── edit_prompt_dialog.dart
│   │   │   ├── fullscreen_editor.dart
│   │   │   └── project_header.dart
│   │   ├── voice_composer/
│   │   │   ├── animated_text_field.dart
│   │   │   ├── plus_menu.dart
│   │   │   ├── text_input.dart
│   │   │   └── voice_button.dart
│   │   ├── action_card.dart
│   │   ├── app_drawer.dart
│   │   ├── bluetooth_recording_banner.dart
│   │   ├── chat_bubble.dart
│   │   ├── empty_chat_view.dart
│   │   ├── project_home_view.dart
│   │   ├── reasoning_panel.dart
│   │   ├── recent_chat_list.dart
│   │   ├── voice_composer.dart
│   │   ├── voice_recording_overlay.dart
│   │   └── welcome_view.dart
│   ├── utils/                        # 工具
│   │   ├── app_error.dart
│   │   ├── constants.dart
│   │   ├── dialogs.dart
│   │   ├── document_path_resolver.dart
│   │   ├── error_handler.dart
│   │   ├── markdown_sanitizer.dart
│   │   ├── string_utils.dart
│   │   ├── time_formatter.dart
│   │   └── tts_text_filter.dart
│   └── config/
│       └── app_config.dart
├── android/                          # Android 原生层
│   └── app/src/main/kotlin/com/zlj/voicechat_app/
│       ├── MainActivity.kt
│       ├── AecAudioRecorder.kt           # AEC 录音
│       ├── NativeTtsService.kt           # 原生 TTS
│       ├── SilentAudioPlayer.kt          # 静音激活 MediaSession
│       ├── VoiceChatAccessibilityService.kt
│       ├── VoiceChatEventBus.kt
│       ├── VoiceChatMediaSession.kt
│       └── VoiceChatService.kt
├── docs/                             # 设计文档
│   ├── PRD.md
│   ├── architecture.md
│   ├── tech-stack.md
│   ├── data-model.md
│   ├── development-guide.md
│   ├── mvp-plan.md
│   ├── continuous-voice-chat-design.md
│   ├── project-audit-report.md
│   ├── testing-guide.md
│   └── plan/                         # 8 个 Phase 详细计划
├── test/                             # 测试
│   ├── providers/
│   ├── repositories/
│   └── services/
├── pubspec.yaml                      # 依赖声明
├── analysis_options.yaml             # Lint 配置
└── AGENTS.md                         # 项目规则
```

---

## 4. 架构设计

### 4.1 MVVM 分层架构

```
┌─────────────────────────────────────────────────┐
│                    UI 层                          │
│  ┌──────────┐  ┌──────────┐  ┌───────────────┐  │
│  │ChatScreen│  │ProjectList│ │SettingsScreen │  │
│  └────┬─────┘  └────┬─────┘  └───────┬───────┘  │
│       └──────────────┼───────────────┘           │
│              go_router (ShellRoute)               │
├──────────────────────┼───────────────────────────┤
│              状态管理层 (ViewModel)               │
│  ┌───────────────────┴─────────────────────────┐ │
│  │ ChatProvider / ProjectProvider              │ │
│  │ SettingsProvider / TtsProvider              │ │
│  │ VoiceChatOrchestrator / VoiceChatServiceProvider │ │
│  │ 职责: UI 状态管理，调用 Repositories/DAOs     │ │
│  │ 约束: 不直接调用 Services                    │ │
│  └───────────────────┬─────────────────────────┘ │
├──────────────────────┼───────────────────────────┤
│              业务逻辑层                            │
│  ┌──────────────┐  ┌───────────────────────────┐ │
│  │  Services    │  │  Repositories             │ │
│  │ ├─LlmService │  │  ├─ChatRepository         │ │
│  │ ├─AsrService │  │  ├─ProjectRepository      │ │
│  │ ├─SherpaOnnx │  │  职责: 聚合 Services，     │ │
│  │ VadAsrService│  │  数据转换，对外暴露        │ │
│  │ 职责: 封装    │  │  干净领域模型              │ │
│  │ 外部 API      │  │                           │ │
│  └──────┬───────┘  └────────────┬──────────────┘ │
├─────────┼───────────────────────┼─────────────────┤
│         │      数据层 (drift)    │                 │
│         │  ┌────────────────────┴──────────┐      │
│         │  │ DAOs: ProjectDao / MessageDao │      │
│         │  │       ChatDao                 │      │
│         │  │ 职责: 封装数据库操作             │      │
│         │  └───────────────────────────────┘      │
├─────────┼─────────────────────────────────────────┤
│  原生层 (Android Kotlin)                           │
│  ┌────────────────┐  ┌────────────────────────┐   │
│  │VoiceChatService │  │AecAudioRecorder        │   │
│  │(前台 Service)   │  │(VOICE_COMMUNICATION)   │   │
│  │VoiceChatMediaSession                    │   │
│  └────────────────┘  └────────────────────────┘   │
└───────────────────────────────────────────────────┘
```

### 4.2 分层约束

| 层级                    | 允许调用                                        | 禁止调用                     |
| ----------------------- | ----------------------------------------------- | ---------------------------- |
| Views (screens/widgets) | Providers (通过 `context.read`/`context.watch`) | Services, DAOs, Repositories |
| Providers (ViewModels)  | Repositories, DAOs                              | Services                     |
| Repositories            | Services, DAOs, domain/models                   | -                            |
| Services                | 外部 API (dio)                                  | 数据库                       |
| DAOs                    | AppDatabase                                     | -                            |

---

## 5. 启动流程与依赖注入

### 入口文件: [main.dart](file:///d:/Repos/LLM/lib/main.dart)

```dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VoiceChatAppWithProviders());
}
```

`VoiceChatAppWithProviders` 通过 `get_it` 配置依赖注入：

1. 注册单例：`AppDatabase`、`MessageDao`、`ProjectDao`、`ChatDao`
2. 注册工厂：`LlmService`、`AsrService`、`TtsService` 等
3. 在 `build()` 中通过 `MultiProvider` 注入所有 Provider

### 关键依赖关系图

```
get_it (DI Container)
│
├─ AppDatabase ───────────────────────┐
│  ├─ MessageDao (依赖 AppDatabase)   │
│  ├─ ProjectDao (依赖 AppDatabase)   │
│  └─ ChatDao (依赖 AppDatabase)      │
│                                      │
├─ LlmService(apiKey) ──┐             │
│                        ├── ChatRepository
├─ MessageDao ──────────┘             │
│                                      │
├─ ProjectRepository ─────────────────┤
│                                      │
├─ SettingsProvider                    │
│  └─ LlmService(apiKey) (懒初始化)    │
│                                      │
├─ ProjectProvider                     │
│  └─ ProjectRepository               │
│                                      │
├─ ChatProvider                        │
│  └─ ChatRepository                  │
│                                      │
├─ VoiceChatOrchestrator               │
│  └─ SherpaOnnxVadAsrService         │
│                                      │
└─ VoiceChatServiceProvider            │
   └─ MethodChannel / EventChannel     │
```

---

## 6. 路由系统

### 配置: [app.dart](file:///d:/Repos/LLM/lib/app.dart)

使用 `go_router` 声明式路由，`ShellRoute` 包裹统一外壳 `_AppShell`。

| 路由路径    | 页面              | 说明               |
| ----------- | ----------------- | ------------------ |
| `/chat`     | ChatScreen        | 默认首页，对话界面 |
| `/projects` | ProjectListScreen | Project 列表管理   |
| `/settings` | SettingsScreen    | API Key 和模型设置 |

**`_AppShell` 特性**:

- 小屏幕（<600px）: 使用 Material `Drawer`（汉堡菜单）
- 大屏幕（>=600px）: 左侧常驻 280px 宽度的 `AppDrawer` 侧边栏

**主题**: Material 3，`colorSchemeSeed: Colors.blue`，支持明暗模式自动切换。

---

## 7. 领域模型层 (domain/models)

### 7.1 [Project](file:///d:/Repos/LLM/lib/domain/models/project.dart)

```dart
class Project {
  final String id;          // UUID v4，自动生成
  final String name;        // 项目名称
  final String systemPrompt;// 系统指令（角色设定）
  final String summary;     // 项目全局摘要（跨 Chat 汇总）
  final String model;       // 模型名称，默认 "deepseek-chat"
  final double temperature; // 温度参数，默认 0.7
  final List<String> documents; // 文档路径列表
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

| 方法              | 说明                             |
| ----------------- | -------------------------------- |
| `Project({...})`  | 构造函数，id/timestamp 自动生成  |
| `copyWith({...})` | 不可变更新，自动更新 `updatedAt` |

**辅助类**: `CreateProjectInput` — 创建 Project 的输入 DTO。

### 7.2 [Chat](file:///d:/Repos/LLM/lib/domain/models/chat.dart)（v2 新增）

```dart
class Chat {
  final String id;          // UUID v4
  final String? projectId;  // 关联 Project（可为空，独立对话）
  final String title;       // 对话标题（自动生成）
  final String summary;     // 当前会话增量摘要
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

### 7.3 [ChatMessage](file:///d:/Repos/LLM/lib/domain/models/message.dart)

```dart
enum MessageRole { user, assistant }

class ChatMessage {
  final String id;          // UUID v4
  final String chatId;      // 所属 Chat ID（v4 迁移后）
  final MessageRole role;   // user 或 assistant
  final String content;     // 消息文本
  final DateTime timestamp;
  final String? audioPath;  // 用户语音文件路径（可选）
}
```

| 方法             | 说明                                                |
| ---------------- | --------------------------------------------------- |
| `toLLMMessage()` | 转换为 LLM API 格式 `{'role': ..., 'content': ...}` |

**辅助函数**: `buildContextMessages()` — 组装 LLM 上下文，按顺序拼接 system prompt + 历史消息（最多 20 条）+ 当前用户消息。

### 7.4 [AppSettings](file:///d:/Repos/LLM/lib/domain/models/settings.dart)

```dart
class AppSettings {
  final String deepseekApiKey;
  final String model;
  final bool ttsEnabled;
  final double ttsSpeed;
  final int maxHistoryLength;
  final InteractionMode interactionMode;
  final double vadMinSilenceDuration;  // VAD 静默超时（秒）
}
```

---

## 8. 数据库层 (database)

### 8.1 表结构

| 表名         | 字段                                                                              | 说明               |
| ------------ | --------------------------------------------------------------------------------- | ------------------ |
| **Projects** | id, name, systemPrompt, summary, model, temperature, documents, createdAt, updatedAt | 对话项目           |
| **Chats**    | id, projectId, title, summary, createdAt, updatedAt（v2 新增）                      | 对话会话           |
| **Messages** | id, chatId, role, content, timestamp, audioPath                                    | 聊天记录           |

### 8.2 [AppDatabase](file:///d:/Repos/LLM/lib/database/database.dart)

- `@DriftDatabase(tables: [Projects, Messages, Chats])`
- `schemaVersion => 4`（含 3 次迁移）
- 迁移逻辑：v1→v2 新增 Chats 表；v2→v3 新增 summary 字段；v3→v4 Messages 表重构

### 8.3 DAO

| DAO                                                                   | 方法                                            | 状态 |
| --------------------------------------------------------------------- | ------------------------------------------------ | ---- |
| [ProjectDao](file:///d:/Repos/LLM/lib/database/daos/project_dao.dart) | create, getAll, getById, update, delete          | ✅ |
| [MessageDao](file:///d:/Repos/LLM/lib/database/daos/message_dao.dart) | insert, getByChatId, getLastN, deleteByChatId    | ✅ |
| [ChatDao](file:///d:/Repos/LLM/lib/database/daos/chat_dao.dart)       | create, getAll, getById, getByProjectId, updateTitle, updateSummary, delete | ✅ |

---

## 9. 服务层 (services)

### 9.1 [LlmService](file:///d:/Repos/LLM/lib/services/llm_service.dart)

封装 DeepSeek API（OpenAI 兼容格式），使用 `dio` 进行 HTTP 通信。

| 方法                                         | 返回类型         | 说明                                                                      |
| -------------------------------------------- | ---------------- | ------------------------------------------------------------------------- |
| `chatStream({messages, model, temperature})` | `Stream<String>` | **SSE 流式对话**。逐 token 输出，自动处理 `data: ` 行解析和 `[DONE]` 终止 |
| `chatSync({messages, model, temperature})`   | `Future<String>` | 非流式对话（备用）                                                        |

### 9.2 [AsrService](file:///d:/Repos/LLM/lib/services/asr_service.dart)

封装讯飞一句话识别 API（在线备选）。

| 方法                       | 返回类型         | 说明                       |
| -------------------------- | ---------------- | -------------------------- |
| `recognize(audioFilePath)` | `Future<String>` | 上传音频文件，返回识别文本 |

### 9.3 [SherpaOnnxVadAsrService](file:///d:/Repos/LLM/lib/services/sherpa_onnx_vad_asr_service.dart)（Phase 7 新增）

端侧 VAD + ASR 流水线。

| 方法                  | 说明                                |
| --------------------- | ----------------------------------- |
| `initialize()`        | 加载 Silero VAD + SenseVoice 识别器 |
| `startListening()`    | 启动 AEC 录音，开始 VAD 检测        |
| `stopListening()`     | 停止录音，flush 剩余音频            |
| `vadEventStream`      | VAD 事件流（speechStart / speechEnd）|
| `asrResultStream`     | ASR 结果流（识别文本）              |
| `updateVadThreshold()`| 动态调整 VAD 阈值                   |

### 9.4 [TtsService](file:///d:/Repos/LLM/lib/services/tts_service.dart)

MethodChannel 封装原生 TTS。

| 方法          | 说明           |
| ------------- | -------------- |
| `speak(text)` | 调用原生 TTS   |
| `stop()`      | 停止朗读       |

### 9.5 [AecRecorderService](file:///d:/Repos/LLM/lib/services/aec_recorder_service.dart)（Phase 7 新增）

Flutter 层封装 AEC 录音 MethodChannel。

| 方法                  | 说明                                |
| --------------------- | ----------------------------------- |
| `start(onAudioData)`  | 启动录音，回调 PCM 16bit 样本       |
| `stop()`              | 停止录音                            |

---

## 10. 仓库层 (repositories)

### 10.1 [ChatRepository](file:///d:/Repos/LLM/lib/data/repositories/chat_repository.dart)

对话业务逻辑核心，聚合 `LlmService` + `MessageDao` + `ChatDao`。

| 方法                                                   | 说明                           |
| ------------------------------------------------------ | ------------------------------ |
| `createChat()`                                         | 创建新 Chat                    |
| `getHistory(chatId)`                                   | 获取历史消息                   |
| `saveUserMessage(chatId, content)`                     | 保存用户消息到数据库           |
| `saveAssistantMessage(chatId, content)`                | 保存 AI 回复到数据库           |
| `chatStream({project, history, userMessage})`          | 构建上下文 → 调用 LLM 流式 API |
| `generateTitle(firstMessage)`                          | 自动生成 Chat 标题             |
| `buildContext(project, history, userMessage)`          | 组装 LLM 上下文（5 层策略）    |

### 10.2 [ProjectRepository](file:///d:/Repos/LLM/lib/data/repositories/project_repository.dart)

Project CRUD 操作。

| 方法                               | 说明                                 |
| ---------------------------------- | ------------------------------------ |
| `create(input)`                    | 创建 Project                         |
| `getAll()`                         | 获取所有 Project                     |
| `getById(id)`                      | 按 ID 查询                           |
| `update(id, {...})`                | 更新 Project                         |
| `delete(id)`                       | 删除 Project（级联删除关联 Chat）    |

---

## 11. 状态管理层 (providers)

所有 Provider 继承 `ChangeNotifier`，通过 `notifyListeners()` 通知 UI 更新。

### 11.1 [ChatProvider](file:///d:/Repos/LLM/lib/providers/chat_provider.dart)

管理对话消息列表和流式响应状态。

```dart
状态枚举: ChatState { idle, loading, streaming, error }
```

| 属性                      | 类型                | 说明               |
| ------------------------- | ------------------- | ------------------ |
| `messages`                | `List<ChatMessage>` | 已完成的消息列表   |
| `state`                   | `ChatState`         | 当前状态           |
| `currentStreamingContent` | `String`            | 正在流式输出的内容 |
| `currentStreamingReasoning`| `String`           | 正在流式的思考内容 |
| `errorMessage`            | `String`            | 错误信息           |

| 方法                                         | 说明                                                  |
| -------------------------------------------- | ----------------------------------------------------- |
| `loadMessages()`                             | 加载 Chat 的历史消息                                  |
| `sendMessage({content})`                     | 发送消息：保存用户消息 → 调用 LLM 流式 → 保存 AI 回复 |
| `cancelStreaming()`                          | 取消当前流式输出                                      |
| `processToken(token)`                        | 处理流式 token（区分 content / reasoning）            |

### 11.2 [ProjectProvider](file:///d:/Repos/LLM/lib/providers/project_provider.dart)

管理 Project 列表和当前选中项目。

| 属性             | 类型            | 说明               |
| ---------------- | --------------- | ------------------ |
| `projects`       | `List<Project>` | 所有 Project       |
| `currentProject` | `Project?`      | 当前选中的 Project |

### 11.3 [VoiceChatOrchestrator](file:///d:/Repos/LLM/lib/providers/voice_chat_orchestrator.dart)（Phase 7 新增）

对话模式总调度，状态机驱动。

```dart
状态枚举: ConversationMode { idle, listening, recording, processing, speaking }
```

| 属性         | 类型             | 说明               |
| ------------ | ---------------- | ------------------ |
| `mode`       | `ConversationMode`| 当前对话模式状态   |
| `statusText` | `String`         | 状态描述文本       |
| `isInConversation` | `bool`   | 是否在对话模式中   |
| `modelsReady`| `bool`           | 模型是否就绪       |

| 方法                           | 说明                                |
| ------------------------------ | ----------------------------------- |
| `toggleConversationMode()`     | 蓝牙按键触发：进入/退出对话模式     |
| `enterConversationMode()`      | 初始化 VAD+ASR，进入 listening      |
| `exitConversationMode()`       | 停止所有，回到 idle                 |
| `bindProviders()`              | 绑定 ChatProvider / TtsProvider 等  |
| `ensureModelsReady()`          | 检查/解压 sherpa_onnx 模型          |

### 11.4 [SettingsProvider](file:///d:/Repos/LLM/lib/providers/settings_provider.dart)

管理应用设置和 API Key。使用 `SharedPreferences` 持久化。

| 属性         | 类型          | 说明                                 |
| ------------ | ------------- | ------------------------------------ |
| `settings`   | `AppSettings` | 当前设置                             |
| `apiKey`     | `String`      | 当前 API Key                         |
| `hasApiKey`  | `bool`        | 是否已配置 API Key                   |

### 11.5 [TtsProvider](file:///d:/Repos/LLM/lib/providers/tts_provider.dart)

管理 TTS 状态。

| 属性         | 类型   | 说明           |
| ------------ | ------ | -------------- |
| `isSpeaking` | `bool` | 是否正在朗读   |

| 方法         | 说明           |
| ------------ | -------------- |
| `speak(text)`| 调用 TTS       |
| `stop()`     | 停止朗读       |

---

## 12. UI 层

### 12.1 Screen 页面

#### [ChatScreen](file:///d:/Repos/LLM/lib/screens/chat_screen.dart)

主对话界面，`StatefulWidget`。

**UI 结构**:

```
Scaffold
├── AppBar (显示当前 Chat 标题，流式时显示停止按钮)
├── Body
│   ├── 空状态: 图标 + 引导文字
│   ├── 加载中: CircularProgressIndicator
│   ├── 消息列表: ListView.builder
│   │   ├── ChatBubble (历史消息)
│   │   └── StreamingBubble (流式输出中的消息)
│   └── 错误条: 红色背景错误信息
└── BottomBar
    ├── 麦克风按钮 (对话模式 Toggle)
    ├── TextField (文字输入)
    └── 发送按钮
```

#### [ProjectListScreen](file:///d:/Repos/LLM/lib/screens/project_list_screen.dart)

Project 管理页面。

#### [SettingsScreen](file:///d:/Repos/LLM/lib/screens/settings_screen.dart)

设置页面，包含：

1. **DeepSeek API Key**: 密码输入框 + 可见性切换
2. **模型设置**: 下拉选择 + TTS 开关 + VAD 参数
3. **关于**: 版本信息

### 12.2 Widget 组件

#### [AppDrawer](file:///d:/Repos/LLM/lib/widgets/app_drawer.dart)

侧边导航抽屉，显示最近 Chat 列表和 Projects 列表。

#### [ChatBubble](file:///d:/Repos/LLM/lib/widgets/chat_bubble.dart)

聊天气泡组件，支持 reasoning 内容折叠显示。

#### [ReasoningPanel](file:///d:/Repos/LLM/lib/widgets/reasoning_panel.dart)

思考过程面板，可展开/折叠。

---

## 13. 工具层 (utils)

### [AppConstants](file:///d:/Repos/LLM/lib/utils/constants.dart)

静态常量类。

| 常量                 | 值                              | 说明                  |
| -------------------- | ------------------------------- | --------------------- |
| `appName`            | `'VoiceChat'`                   | 应用名称              |
| `defaultModel`       | `'deepseek-chat'`               | 默认 LLM 模型         |
| `deepseekBaseUrl`    | `'https://api.deepseek.com/v1'` | DeepSeek API 地址     |
| `maxHistoryLength`   | `20`                            | 默认历史消息条数      |

### [TtsTextFilter](file:///d:/Repos/LLM/lib/utils/tts_text_filter.dart)

TTS 文本过滤，去除 markdown 标记和特殊字符。

---

## 14. Android 原生层

### 14.1 [MainActivity.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/MainActivity.kt)

标准 FlutterActivity，注册 MethodChannel / EventChannel。

### 14.2 [VoiceChatService.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatService.kt)

前台 Service，实现：

- `startForeground()` 通知
- `WakeLock` 持有（息屏保活）
- `MediaSession` 管理（蓝牙按键拦截）

### 14.3 [VoiceChatMediaSession.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatMediaSession.kt)

MediaSession 按键拦截（策略 A）。

- 拦截 KEYCODE_HEADSETHOOK
- `SilentAudioPlayer` 激活 MediaSession

### 14.4 [AecAudioRecorder.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/AecAudioRecorder.kt)（Phase 7 新增）

AEC 录音器。

- `VOICE_COMMUNICATION` 音频源
- `AcousticEchoCanceler` + `NoiseSuppressor`
- EventChannel 实时推送 PCM 帧

### 14.5 [NativeTtsService.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/NativeTtsService.kt)

原生 TTS 服务。

- `android.speech.tts.TextToSpeech`
- MethodChannel 回调

### 14.6 构建配置

| 配置项           | 值                      | 说明         |
| ---------------- | ----------------------- | ------------ |
| `applicationId`  | `com.zlj.voicechat_app` | 应用 ID      |
| `minSdk`         | 26 (Android 8.0)        | 最低版本     |
| `targetSdk`      | 34 (Android 14)         | 目标版本     |
| `compileSdk`     | 36                      | 编译版本     |
| `kotlin_version` | 1.9.22                  | Kotlin 版本  |

---

## 15. 核心数据流

### 15.1 文字对话流程

```
用户输入文字 → 点击发送
    │
    ▼
ChatScreen._sendMessage()
    │
    ├─ 校验 Chat 存在
    ├─ 校验 API Key 已配置
    │
    ▼
ChatProvider.sendMessage()
    │
    ├─ 1. ChatRepository.saveUserMessage() → 保存用户消息
    ├─ 2. ChatRepository.chatStream() → 调用 LLM 流式 API
    │      └─ LlmService.chatStream() → SSE 解析
    │
    ├─ 3. listen(token) → 逐 token 追加到 _currentStreamingContent
    │      └─ notifyListeners() → UI 更新 StreamingBubble
    │
    └─ 4. onDone → ChatRepository.saveAssistantMessage()
           └─ notifyListeners() → UI 追加 ChatBubble
```

### 15.2 对话模式流程（Phase 7 新增）

```
用户按蓝牙耳机键
    │
    ▼
VoiceChatMediaSession.onMediaButtonEvent()
    │  EventChannel → Flutter
    ▼
VoiceChatOrchestrator.toggleConversationMode()
    │
    ▼
enterConversationMode()
    ├─ ensureModelsReady() → 解压 sherpa_onnx 模型
    ├─ 初始化 VAD + ASR
    ├─ 确保当前 Chat 存在
    └─ 状态 → listening
    │
    ▼
VAD 检测到人声
    │
    ▼
状态 → recording
    │
    ▼
VAD 检测静音超时
    │
    ▼
状态 → processing
    ├─ 停止录音
    ├─ ASR 识别
    ├─ LLM 流式请求
    │
    ▼
LLM 完成
    │
    ▼
状态 → speaking
    ├─ TTS 播放
    ├─ VAD 持续监听（Barge-in）
    │
    ▼
TTS 完成 / Barge-in
    │
    ▼
状态 → listening（循环）
    │
用户再次按耳机键
    │
    ▼
exitConversationMode() → 状态 → idle
```

### 15.3 Barge-in 打断流程

```
TTS 播放中
    │
    ▼
VAD 持续监听（阈值调高防回声）
    │
    ▼
检测到用户说话
    │
    ▼
_handleBargeIn()
    ├─ 停止 TTS
    ├─ 取消 LLM 流式
    ├─ 状态 → recording
    └─ 开始新录音
```

---

## 16. 配置文件

### 16.1 [pubspec.yaml](file:///d:/Repos/LLM/pubspec.yaml)

**生产依赖**: 见 [tech-stack.md](file:///d:/Repos/LLM/docs/tech-stack.md)

**assets**:
- `assets/sherpa_models/silero_vad.onnx`
- `assets/sherpa_models/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/model.int8.onnx`
- `assets/sherpa_models/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/tokens.txt`
- `assets/test_audio/sample.wav`

### 16.2 [analysis_options.yaml](file:///d:/Repos/LLM/analysis_options.yaml)

基于 `flutter_lints`，额外规则：

- `prefer_const_constructors`: true
- `prefer_const_declarations`: true
- `avoid_print`: false（允许 print 调试）

### 16.3 [AGENTS.md](file:///d:/Repos/LLM/AGENTS.md)

项目 AI 协作规则，定义技术栈锁定、MVVM 分层约束、命名规范、行为规则等。

---

## 17. 开发环境与运行

### 环境要求

| 工具           | 版本    | 用途                               |
| -------------- | ------- | ---------------------------------- |
| Flutter SDK    | >= 3.24 | 跨平台框架                         |
| Dart SDK       | >= 3.0  | 语言                               |
| Android Studio | 最新    | Android SDK + 模拟器               |
| VS Code        | 最新    | 编辑器（推荐 Flutter + Dart 插件） |

### 运行命令

```bash
# 安装依赖
flutter pub get

# 生成 drift 代码
dart run build_runner build --delete-conflicting-outputs

# 运行（需要连接 Android 设备或模拟器）
flutter run

# 构建 APK
flutter build apk --release
```

### 第三方服务账号

| 服务         | 用途    | 注册地址              |
| ------------ | ------- | --------------------- |
| DeepSeek     | LLM API | platform.deepseek.com |
| 讯飞开放平台 | ASR 备选 | xfyun.cn              |

---

## 18. 当前实现状态

### Phase 完成度

| 模块                          | 状态    | 说明                               |
| ----------------------------- | ------- | ---------------------------------- |
| Flutter 项目初始化            | ✅ 完成 | 项目结构、依赖配置                 |
| go_router 路由                | ✅ 完成 | ShellRoute + 3 个页面              |
| Provider 状态管理             | ✅ 完成 | 6 个 Provider 全部注入             |
| ChatScreen UI                 | ✅ 完成 | 聊天气泡、流式输出、输入框         |
| ProjectListScreen UI          | ✅ 完成 | 创建/删除/切换 Project             |
| SettingsScreen UI             | ✅ 完成 | API Key 配置、模型选择、TTS 开关   |
| LlmService                    | ✅ 完成 | SSE 流式解析 + reasoning 提取      |
| AsrService                    | ✅ 完成 | 讯飞 API 封装                      |
| SherpaOnnxVadAsrService       | ⚠️ 完成 | 端侧 VAD+ASR，待实机验证           |
| TtsService                    | ✅ 完成 | NativeTtsService.kt + MethodChannel |
| AppDatabase (drift)           | ✅ 完成 | schemaVersion=4，含迁移逻辑        |
| MessageDao / ChatDao / ProjectDao | ✅ 完成 | drift 代码生成                     |
| ChatRepository                | ✅ 完成 | 含 Chat CRUD + 流式对话 + 摘要     |
| ProjectRepository             | ✅ 完成 | Project CRUD                       |
| VoiceChatOrchestrator         | ⚠️ 完成 | 状态机 + Barge-in，待实机验证      |
| VoiceChatService (Kotlin)     | ✅ 完成 | 前台 Service + WakeLock            |
| VoiceChatMediaSession (Kotlin)| ✅ 完成 | MediaSession 按键拦截              |
| AecAudioRecorder (Kotlin)     | ✅ 完成 | VOICE_COMMUNICATION + AEC          |
| NativeTtsService (Kotlin)     | ✅ 完成 | 原生 TextToSpeech                  |
| 测试                          | ✅ 完成 | 17 个测试全过                      |

### 关键待完成项

1. **Phase 5 息屏保活**: 白名单引导、自启动引导、多任务锁定引导
2. **Phase 6 自测打磨**: 实机测试、VAD 阈值调优、Barge-in 效果验证
3. **Phase 2 收尾**: 按键防抖、无障碍引导页、策略切换机制
4. **TTS 升级**: Edge TTS 集成（V2）

---

## 19. 开发计划

### MVP Phase 规划

| Phase   | 内容                        | 预估时间 | 风险 |
| ------- | --------------------------- | -------- | ---- |
| Phase 0 | ✅ 项目初始化 + 基础 UI     | 2-3 天   | 低   |
| Phase 1 | ✅ 前台 Service + MediaSession | 4-6 天   | 中   |
| Phase 2 | ⚠️ 蓝牙按键拦截 (策略 A + B) | 4-6 天   | 中   |
| Phase 3 | ✅ 录音 → ASR → LLM → TTS 链路 | 3-4 天   | 低   |
| Phase 4 | ✅ Project 系统             | 2-3 天   | 低   |
| Phase 5 | ❌ 息屏保活 + 白名单引导    | 2-3 天   | 低   |
| Phase 6 | ❌ 自测打磨 (按键模式)      | 5-7 天   | 中   |
| Phase 7 | ⚠️ VAD 连续对话模式         | 2-3 周   | 中   |

### 关键里程碑

```
Week 1:  Phase 0 ✅ — 项目初始化，文字聊天可用
Week 2:  Phase 1 ✅ — 前台 Service + MediaSession
Week 3-4: Phase 2 ⚠️ — 蓝牙按键拦截
Week 4-5: Phase 3 ✅ — 核心语音闭环
Week 5-6: Phase 4 ✅ — Project 系统
Week 6-7: Phase 5 — 息屏保活
Week 8-9: Phase 6 — 自测打磨

Week 8-11: V0.2 — 连续对话模式（sherpa_onnx + 状态机 + Barge-in）
```

---

## 附录 A: 核心文件清单

| 文件                                                                                                                | 说明               |
| ------------------------------------------------------------------------------------------------------------------- | ------------------ |
| [lib/main.dart](file:///d:/Repos/LLM/lib/main.dart)                                                                 | 入口 + DI          |
| [lib/app.dart](file:///d:/Repos/LLM/lib/app.dart)                                                                   | MaterialApp + 路由 |
| [lib/injection.dart](file:///d:/Repos/LLM/lib/injection.dart)                                                       | get_it 依赖注入    |
| [lib/domain/models/chat.dart](file:///d:/Repos/LLM/lib/domain/models/chat.dart)                                     | Chat 模型          |
| [lib/domain/models/message.dart](file:///d:/Repos/LLM/lib/domain/models/message.dart)                               | 消息模型           |
| [lib/domain/models/project.dart](file:///d:/Repos/LLM/lib/domain/models/project.dart)                               | 项目模型           |
| [lib/database/database.dart](file:///d:/Repos/LLM/lib/database/database.dart)                                       | drift 数据库       |
| [lib/providers/voice_chat_orchestrator.dart](file:///d:/Repos/LLM/lib/providers/voice_chat_orchestrator.dart)       | 对话模式状态机     |
| [lib/providers/chat_provider.dart](file:///d:/Repos/LLM/lib/providers/chat_provider.dart)                           | 对话状态管理       |
| [lib/services/sherpa_onnx_vad_asr_service.dart](file:///d:/Repos/LLM/lib/services/sherpa_onnx_vad_asr_service.dart)   | VAD+ASR 流水线     |
| [lib/services/llm_service.dart](file:///d:/Repos/LLM/lib/services/llm_service.dart)                                 | LLM API 封装       |
| [android/app/src/main/kotlin/com/zlj/voicechat_app/AecAudioRecorder.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/AecAudioRecorder.kt) | AEC 录音           |
| [android/app/src/main/kotlin/com/zlj/voicechat_app/NativeTtsService.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/NativeTtsService.kt) | 原生 TTS           |
| [android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatMediaSession.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/zlj/voicechat_app/VoiceChatMediaSession.kt) | MediaSession       |

## 附录 B: 类关系图

```
┌──────────────────────────────────────────────────────────┐
│                     main.dart                            │
│              VoiceChatAppWithProviders                   │
│                                                          │
│  MultiProvider(                                          │
│    SettingsProvider ─── SharedPreferences                │
│        │                                                 │
│    ProjectProvider ─── ProjectRepository                 │
│        │              └── ProjectDao ─── AppDatabase     │
│        │                                                 │
│    ChatProvider ─── ChatRepository                       │
│        │   ├── LlmService(apiKey)                        │
│        │   ├── MessageDao ─── AppDatabase                │
│        │   └── ChatDao ─── AppDatabase                   │
│        │                                                 │
│    VoiceChatOrchestrator ─── SherpaOnnxVadAsrService    │
│        │              └── AecRecorderService             │
│        │                                                 │
│    VoiceChatServiceProvider ─── MethodChannel            │
│  )                                                       │
│                                                          │
│  child: VoiceChatApp                                     │
└────────────────────────┬─────────────────────────────────┘
                         │
┌────────────────────────▼─────────────────────────────────┐
│                     app.dart                             │
│                  VoiceChatApp                            │
│                                                          │
│  MaterialApp.router(                                     │
│    routerConfig: GoRouter(                               │
│      ShellRoute(                                         │
│        builder: _AppShell (AppDrawer + child)             │
│        routes: [                                         │
│          /chat      → ChatScreen                         │
│          /projects  → ProjectListScreen                  │
│          /settings  → SettingsScreen                     │
│        ]                                                 │
│      )                                                   │
│    )                                                     │
│  )                                                       │
└──────────────────────────────────────────────────────────┘
```
