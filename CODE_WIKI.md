# VoiceChat App — Code Wiki

> 版本: 0.1.0+1 | 更新时间: 2026-05-15 | 平台: Flutter (Android)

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

**演进路径**: 按键触发 (V0.1) → VAD 免按键 (V0.2) → 智能混合模式 (V0.3+)

---

## 2. 技术栈

| 层面        | 选型                                | 版本       | 说明                    |
| ----------- | ----------------------------------- | ---------- | ----------------------- |
| 跨平台框架  | Flutter                             | 3.24+      | 底层控制力强            |
| 语言        | Dart                                | 3.x        |                         |
| 状态管理    | Provider                            | ^6.1.0     | ChangeNotifier 模式     |
| 路由        | go_router                           | ^14.0.0    | 声明式路由              |
| HTTP 客户端 | dio                                 | ^5.4.0     | 支持 SSE 流式响应       |
| 数据库      | drift (计划中)                      | -          | SQLite ORM，当前为 Stub |
| 录音        | record (计划中)                     | -          | 当前为 Stub             |
| TTS         | flutter_tts (计划中)                | -          | 当前为 Stub             |
| 蓝牙        | flutter_blue_plus (计划中)          | -          | 当前为 Stub             |
| 后台音频    | audio_service + just_audio (计划中) | -          | 当前为 Stub             |
| ASR         | 讯飞一句话识别 API                  | REST       |                         |
| LLM         | DeepSeek API (OpenAI 兼容)          | REST + SSE | 流式输出                |
| 本地存储    | shared_preferences                  | ^2.2.0     | API Key 持久化          |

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
│   ├── data/                         # 数据层
│   │   ├── models/                   # API 原始响应模型
│   │   │   ├── deepseek_response.dart
│   │   │   └── xunfei_asr_response.dart
│   │   └── repositories/            # 仓库层（聚合 Services，转换数据）
│   │       ├── chat_repository.dart
│   │       └── project_repository.dart
│   ├── domain/                       # 领域层
│   │   └── models/                   # 干净领域模型
│   │       ├── message.dart
│   │       ├── project.dart
│   │       └── settings.dart
│   ├── database/                     # 数据库层 (drift，当前为 Stub)
│   │   ├── database.dart
│   │   ├── tables.dart
│   │   └── daos/
│   │       ├── message_dao.dart
│   │       └── project_dao.dart
│   ├── providers/                    # 状态管理 (ViewModel)
│   │   ├── chat_provider.dart
│   │   ├── project_provider.dart
│   │   ├── recording_provider.dart
│   │   └── settings_provider.dart
│   ├── services/                     # 外部 API 封装
│   │   ├── asr_service.dart
│   │   ├── llm_service.dart
│   │   └── tts_service.dart
│   ├── screens/                      # 页面 (View)
│   │   ├── chat_screen.dart
│   │   ├── project_list_screen.dart
│   │   └── settings_screen.dart
│   ├── widgets/                      # 复用组件
│   │   ├── app_drawer.dart
│   │   └── chat_bubble.dart
│   └── utils/
│       └── constants.dart
├── android/                          # Android 原生层
│   └── app/src/main/kotlin/com/yourcompany/voicechat_app/
│       ├── MainActivity.kt
│       ├── VoiceChatService.kt
│       └── VoiceChatAccessibilityService.kt
├── docs/                             # 设计文档
│   ├── PRD.md
│   ├── architecture.md
│   ├── tech-stack.md
│   ├── data-model.md
│   ├── development-guide.md
│   ├── mvp-plan.md
│   └── plan/                         # 8 个 Phase 详细计划
├── test/                             # 测试（当前为空）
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
│  │ ChatProvider / RecordingProvider            │ │
│  │ ProjectProvider / SettingsProvider           │ │
│  │ 职责: UI 状态管理，调用 Repositories/DAOs     │ │
│  │ 约束: 不直接调用 Services                    │ │
│  └───────────────────┬─────────────────────────┘ │
├──────────────────────┼───────────────────────────┤
│              业务逻辑层                            │
│  ┌──────────────┐  ┌───────────────────────────┐ │
│  │  Services    │  │  Repositories             │ │
│  │ ├─AsrService │  │  ├─ChatRepository         │ │
│  │ ├─LlmService │  │  ├─ProjectRepository      │ │
│  │ ├─TtsService │  │  职责: 聚合 Services，     │ │
│  │ 职责: 封装    │  │  数据转换，对外暴露        │ │
│  │ 外部 API      │  │  干净领域模型              │ │
│  └──────┬───────┘  └────────────┬──────────────┘ │
├─────────┼───────────────────────┼─────────────────┤
│         │      数据层 (drift)    │                 │
│         │  ┌────────────────────┴──────────┐      │
│         │  │ DAOs: ProjectDao / MessageDao  │      │
│         │  │ 职责: 封装数据库操作             │      │
│         │  └───────────────────────────────┘      │
├─────────┼─────────────────────────────────────────┤
│  原生层 (Android Kotlin)                           │
│  ┌────────────────┐  ┌────────────────────────┐   │
│  │VoiceChatService │  │AccessibilityService     │   │
│  │(前台 Service)   │  │(策略 B: 按键拦截兜底)   │   │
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
  runApp(const VoiceChatAppProvider());
}
```

`VoiceChatAppProvider` 是一个 `StatefulWidget`，负责：

1. 在 `initState()` 中创建顶层依赖实例:
   - `AppDatabase()` — 数据库实例
   - `MessageDao` — 消息 DAO
   - `ProjectRepository` — 项目仓库
   - `ChatRepository` — 对话仓库（依赖 `LlmService` + `MessageDao`）

2. 在 `build()` 中通过 `MultiProvider` 注入 4 个 Provider:
   - `SettingsProvider` — 加载 API Key 等设置
   - `ProjectProvider` — 加载 Project 列表
   - `ChatProvider` — 管理对话状态
   - `RecordingProvider` — 管理录音状态

3. 在 `dispose()` 中关闭数据库。

### 关键依赖关系图

```
VoiceChatAppProvider (DI Container)
│
├─ AppDatabase ───────────────────────┐
│  ├─ MessageDao (依赖 AppDatabase)   │
│  └─ ProjectDao (依赖 AppDatabase)   │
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
└─ RecordingProvider                   │
```

**注意**: `SettingsProvider` 内部持有自己的 `LlmService` 实例（通过 API Key 懒初始化），与 `ChatRepository` 中的 `LlmService` 相互独立。当前架构中，`ChatRepository` 在创建时使用空 API Key，因此在实际使用中需要通过 `SettingsProvider` 的 `llmService` 来获取正确配置的 `LlmService`。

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
  final String model;       // 模型名称，默认 "deepseek-chat"
  final double temperature; // 温度参数，默认 0.7
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

| 方法              | 说明                             |
| ----------------- | -------------------------------- |
| `Project({...})`  | 构造函数，id/timestamp 自动生成  |
| `copyWith({...})` | 不可变更新，自动更新 `updatedAt` |

**辅助类**: `CreateProjectInput` — 创建 Project 的输入 DTO。

### 7.2 [ChatMessage](file:///d:/Repos/LLM/lib/domain/models/message.dart)

```dart
enum MessageRole { user, assistant }

class ChatMessage {
  final String id;          // UUID v4
  final String projectId;   // 所属 Project ID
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

### 7.3 [AppSettings](file:///d:/Repos/LLM/lib/domain/models/settings.dart)

```dart
enum InteractionMode { button, vad, smart }

class AppSettings {
  final String deepseekApiKey;       // DeepSeek API Key
  final String model;                // 默认模型
  final bool ttsEnabled;             // TTS 开关
  final double ttsSpeed;             // TTS 语速
  final int maxHistoryLength;        // 历史消息最大条数
  final InteractionMode interactionMode; // 交互模式
}
```

| 方法                       | 说明                                                     |
| -------------------------- | -------------------------------------------------------- |
| `copyWith({...})`          | 不可变更新                                               |
| `toMap()`                  | 序列化为 `Map<String, String>`（用于 SharedPreferences） |
| `AppSettings.fromMap(map)` | 从 Map 反序列化                                          |

---

## 8. 数据库层 (database)

> **当前状态**: Stub 实现，待集成 drift ORM。

### 8.1 表结构 (计划)

| 表名         | 字段                                                                              | 说明               |
| ------------ | --------------------------------------------------------------------------------- | ------------------ |
| **Projects** | id, name, systemPrompt, model, temperature, createdAt, updatedAt                  | 对话项目           |
| **Messages** | id, projectId (FK→Projects), role (user/assistant), content, timestamp, audioPath | 聊天记录，级联删除 |
| **Settings** | key, value                                                                        | 键值对设置         |

### 8.2 [AppDatabase](file:///d:/Repos/LLM/lib/database/database.dart)

当前为 Stub 实现，仅提供构造函数和空的 `dispose()` 方法。计划使用 drift 的 `@DriftDatabase` 注解 + `build_runner` 代码生成。

### 8.3 [tables.dart](file:///d:/Repos/LLM/lib/database/tables.dart)

当前为简单 Dart 类定义（非 drift 表），用作数据模型参考。

### 8.4 DAO

| DAO                                                                   | 计划方法                                            | 当前状态                 |
| --------------------------------------------------------------------- | --------------------------------------------------- | ------------------------ |
| [ProjectDao](file:///d:/Repos/LLM/lib/database/daos/project_dao.dart) | create, getAll, getById, update, delete             | Stub（返回空/mock 数据） |
| [MessageDao](file:///d:/Repos/LLM/lib/database/daos/message_dao.dart) | insert, getByProjectId, getLastN, deleteByProjectId | Stub（返回空/mock 数据） |

---

## 9. 服务层 (services)

### 9.1 [LlmService](file:///d:/Repos/LLM/lib/services/llm_service.dart)

封装 DeepSeek API（OpenAI 兼容格式），使用 `dio` 进行 HTTP 通信。

```
构造函数参数:
  - apiKey: String (必需)
  - baseUrl: String (默认 "https://api.deepseek.com/v1")
  - dio: Dio? (可选，默认创建新实例)
```

| 方法                                         | 返回类型         | 说明                                                                      |
| -------------------------------------------- | ---------------- | ------------------------------------------------------------------------- |
| `chatStream({messages, model, temperature})` | `Stream<String>` | **SSE 流式对话**。逐 token 输出，自动处理 `data: ` 行解析和 `[DONE]` 终止 |
| `chatSync({messages, model, temperature})`   | `Future<String>` | 非流式对话（备用）                                                        |
| `copyWith({apiKey})`                         | `LlmService`     | 创建新实例（用于 API Key 更新）                                           |

**SSE 解析流程**:

1. 发送 POST 到 `/chat/completions`，设置 `stream: true`
2. 使用 `ResponseType.stream` 获取字节流
3. 按行解析，过滤 `data: ` 前缀，跳过 `[DONE]`
4. 从 JSON 中提取 `choices[0].delta.content`
5. 通过 `yield` 逐 token 输出

**Dio 配置**:

- `connectTimeout`: 10s
- `receiveTimeout`: 30s

### 9.2 [AsrService](file:///d:/Repos/LLM/lib/services/asr_service.dart)

封装讯飞一句话识别 API。

```
构造函数参数:
  - appId: String (讯飞应用 ID)
  - apiKey: String (讯飞 API Key)
  - apiSecret: String (讯飞 API Secret)
  - dio: Dio? (可选)
```

| 方法                       | 返回类型         | 说明                       |
| -------------------------- | ---------------- | -------------------------- |
| `recognize(audioFilePath)` | `Future<String>` | 上传音频文件，返回识别文本 |

**签名流程**:

1. 读取音频文件 → Base64 编码
2. 参数 `{"engine_type": "sms16k", "aue": "wav"}` → Base64
3. HMAC-SHA256 签名: `apiKey + timestamp + paramBase64`
4. POST 到 `https://api.xfyun.cn/v1/service/v1/iat`

> **注意**: 当前 `Hmac` 类为简化实现，生产环境需要使用 `dart:crypto` 包的 `Hmac`。

### 9.3 [TtsService](file:///d:/Repos/LLM/lib/services/tts_service.dart)

当前为 Stub 实现，计划集成 `flutter_tts`。

| 方法          | 返回类型       | 说明                          |
| ------------- | -------------- | ----------------------------- |
| `speak(text)` | `Future<void>` | Stub：仅设置状态后 100ms 重置 |
| `stop()`      | `Future<void>` | Stub：重置状态                |
| `isSpeaking`  | `bool`         | 是否正在朗读                  |

---

## 10. 仓库层 (repositories)

### 10.1 [ChatRepository](file:///d:/Repos/LLM/lib/data/repositories/chat_repository.dart)

对话业务逻辑核心，聚合 `LlmService` + `MessageDao`。

```
依赖:
  - LlmService (通过构造函数注入)
  - MessageDao (通过构造函数注入)
```

| 方法                                                   | 说明                           |
| ------------------------------------------------------ | ------------------------------ |
| `buildContext({project, history, currentUserMessage})` | 组装 LLM 上下文消息列表        |
| `chatStream({project, history, userMessage})`          | 构建上下文 → 调用 LLM 流式 API |
| `saveUserMessage({projectId, content, audioPath})`     | 保存用户消息到数据库           |
| `saveAssistantMessage({projectId, content})`           | 保存 AI 回复到数据库           |
| `getHistory(projectId, {limit})`                       | 获取历史消息                   |

### 10.2 [ProjectRepository](file:///d:/Repos/LLM/lib/data/repositories/project_repository.dart)

Project CRUD 操作。当前为 Stub 实现（直接返回内存对象，无持久化）。

| 方法                               | 说明                                 |
| ---------------------------------- | ------------------------------------ |
| `create(input)`                    | 创建 Project（返回内存对象）         |
| `getAll()`                         | 获取所有 Project（Stub: 返回空列表） |
| `getById(id)`                      | 按 ID 查询（Stub: 返回 null）        |
| `update(id, {name, systemPrompt})` | 更新 Project（Stub: 空操作）         |
| `delete(id)`                       | 删除 Project（Stub: 空操作）         |

---

## 11. 状态管理层 (providers)

所有 Provider 继承 `ChangeNotifier`，通过 `notifyListeners()` 通知 UI 更新。

### 11.1 [ChatProvider](file:///d:/Repos/LLM/lib/providers/chat_provider.dart)

管理对话消息列表和流式响应状态。

```
状态枚举: ChatState { idle, loading, streaming, error }
```

| 属性                      | 类型                | 说明               |
| ------------------------- | ------------------- | ------------------ |
| `messages`                | `List<ChatMessage>` | 已完成的消息列表   |
| `state`                   | `ChatState`         | 当前状态           |
| `currentStreamingContent` | `String`            | 正在流式输出的内容 |
| `errorMessage`            | `String`            | 错误信息           |

| 方法                                         | 说明                                                  |
| -------------------------------------------- | ----------------------------------------------------- |
| `loadMessages(projectId)`                    | 加载 Project 的历史消息                               |
| `sendMessage({project, content, audioPath})` | 发送消息：保存用户消息 → 调用 LLM 流式 → 保存 AI 回复 |
| `cancelStreaming()`                          | 取消当前流式输出                                      |

**流式输出处理**:

1. 保存用户消息到数据库，追加到 `_messages`
2. 设置状态为 `streaming`
3. 订阅 `ChatRepository.chatStream()` 返回的 `Stream<String>`
4. `listen(token)`: 逐 token 追加到 `_currentStreamingContent`
5. `onDone`: 将完整回复保存到数据库，追加到 `_messages`，重置状态为 `idle`
6. `onError`: 设置状态为 `error`，记录错误信息

### 11.2 [ProjectProvider](file:///d:/Repos/LLM/lib/providers/project_provider.dart)

管理 Project 列表和当前选中项目。

| 属性             | 类型            | 说明               |
| ---------------- | --------------- | ------------------ |
| `projects`       | `List<Project>` | 所有 Project       |
| `currentProject` | `Project?`      | 当前选中的 Project |
| `isLoading`      | `bool`          | 加载状态           |

| 方法                                      | 说明                              |
| ----------------------------------------- | --------------------------------- |
| `loadProjects()`                          | 加载 Project 列表，自动选中第一个 |
| `createProject(input)`                    | 创建新 Project 并追加到列表       |
| `setCurrentProject(project)`              | 切换当前 Project                  |
| `deleteProject(id)`                       | 删除 Project，若为当前则自动切换  |
| `updateProject({id, name, systemPrompt})` | 更新 Project 后重新加载列表       |

### 11.3 [RecordingProvider](file:///d:/Repos/LLM/lib/providers/recording_provider.dart)

管理录音状态。当前为 Stub 实现（不执行实际录音）。

```
状态枚举: RecordingState { idle, recording }
```

| 属性            | 类型             | 说明         |
| --------------- | ---------------- | ------------ |
| `state`         | `RecordingState` | 录音状态     |
| `isRecording`   | `bool`           | 是否正在录音 |
| `audioFilePath` | `String?`        | 录音文件路径 |

| 方法                | 说明                         |
| ------------------- | ---------------------------- |
| `startRecording()`  | 开始录音（Stub: 仅切换状态） |
| `stopRecording()`   | 停止录音（Stub: 返回 null）  |
| `cancelRecording()` | 取消录音                     |

### 11.4 [SettingsProvider](file:///d:/Repos/LLM/lib/providers/settings_provider.dart)

管理应用设置和 API Key。使用 `SharedPreferences` 持久化。

| 属性         | 类型          | 说明                                 |
| ------------ | ------------- | ------------------------------------ |
| `settings`   | `AppSettings` | 当前设置                             |
| `llmService` | `LlmService?` | 基于 API Key 懒初始化的 LLM 服务实例 |
| `apiKey`     | `String`      | 当前 API Key                         |
| `hasApiKey`  | `bool`        | 是否已配置 API Key                   |

| 方法                          | 说明                                 |
| ----------------------------- | ------------------------------------ |
| `loadSettings()`              | 从 SharedPreferences 加载设置        |
| `setApiKey(apiKey)`           | 保存 API Key 并重新初始化 LlmService |
| `updateSettings(newSettings)` | 批量更新设置                         |

**`_initLlmService()`**: 当 API Key 非空时创建 `LlmService` 实例，为空时置 null。

---

## 12. UI 层

### 12.1 Screen 页面

#### [ChatScreen](file:///d:/Repos/LLM/lib/screens/chat_screen.dart)

主对话界面，`StatefulWidget`。

**UI 结构**:

```
Scaffold
├── AppBar (显示当前 Project 名称，流式时显示停止按钮)
├── Body
│   ├── 空状态: 图标 + 引导文字
│   ├── 加载中: CircularProgressIndicator
│   ├── 消息列表: ListView.builder
│   │   ├── ChatBubble (历史消息)
│   │   └── StreamingBubble (流式输出中的消息)
│   └── 错误条: 红色背景错误信息
└── BottomBar
    ├── 麦克风按钮 (切换录音状态)
    ├── TextField (文字输入)
    └── 发送按钮 (流式时禁用)
```

**核心方法**:

- `_sendMessage()`: 校验 Project 存在 + API Key 已配置 → 调用 `ChatProvider.sendMessage()` → 滚动到底部
- `_scrollToBottom()`: 动画滚动到列表底部

**依赖的 Provider**:

- `ChatProvider` — 消息列表、状态、流式内容
- `ProjectProvider` — 当前 Project 名称
- `RecordingProvider` — 录音状态（麦克风按钮）
- `SettingsProvider` — API Key 检查

#### [ProjectListScreen](file:///d:/Repos/LLM/lib/screens/project_list_screen.dart)

Project 管理页面，`StatelessWidget`。

**UI 结构**:

```
Scaffold
├── AppBar ("Projects")
├── FAB (+ 创建按钮)
└── Body
    ├── 空状态: 图标 + 引导文字
    └── ListView: _ProjectCard 列表
```

**`_ProjectCard`**:

- 选中状态高亮（`selectedTileColor`）
- 显示 Project 名称和 System Prompt（单行截断）
- `PopupMenuButton`: 删除操作
- `onTap`: 切换当前 Project 并返回对话页

**创建 Project 对话框** (`_showCreateProjectDialog`):

- 名称输入框（必填）
- System Prompt 输入框（可选，最多 3 行）
- 创建按钮调用 `ProjectProvider.createProject()`

#### [SettingsScreen](file:///d:/Repos/LLM/lib/screens/settings_screen.dart)

设置页面，`StatefulWidget`。

**设置项**:

1. **DeepSeek API Key**: 密码输入框 + 可见性切换 + 清除按钮 + 保存按钮
2. **模型设置**: 下拉选择 (`deepseek-chat` / `deepseek-reasoner`) + TTS 开关
3. **关于**: 版本信息 (v0.1.0)

### 12.2 Widget 组件

#### [AppDrawer](file:///d:/Repos/LLM/lib/widgets/app_drawer.dart)

侧边导航抽屉，`StatelessWidget`。

**结构**:

```
Drawer
├── DrawerHeader (头像 + "VoiceChat" + API Key 状态)
├── 历史会话列表 (从 ProjectProvider 获取)
└── 底部导航
    ├── "Projects" → /projects
    └── "设置" → /settings
```

**内部组件**: `_DrawerMenuItem` — 可选中状态的 ListTile。

#### [ChatBubble](file:///d:/Repos/LLM/lib/widgets/chat_bubble.dart)

聊天气泡组件。

**`ChatBubble`**: 显示已完成的消息。

- 用户消息: 右对齐，主色背景，左下圆角小
- AI 消息: 左对齐，灰色背景，右下圆角小
- 底部显示时间戳 (HH:mm)

**`StreamingBubble`**: 显示流式输出中的 AI 消息。

- 左对齐，灰色背景
- 右侧显示小型 `CircularProgressIndicator`（转圈动画）

---

## 13. 工具层 (utils)

### [AppConstants](file:///d:/Repos/LLM/lib/utils/constants.dart)

静态常量类，私有构造函数防止实例化。

| 常量                 | 值                              | 说明                  |
| -------------------- | ------------------------------- | --------------------- |
| `appName`            | `'VoiceChat'`                   | 应用名称              |
| `defaultModel`       | `'deepseek-chat'`               | 默认 LLM 模型         |
| `deepseekBaseUrl`    | `'https://api.deepseek.com/v1'` | DeepSeek API 地址     |
| `prefsKeyApiKey`     | `'deepseek_api_key'`            | SharedPreferences Key |
| `prefsKeySettings`   | `'app_settings'`                | SharedPreferences Key |
| `maxHistoryLength`   | `20`                            | 默认历史消息条数      |
| `maxMessagesPerPage` | `50`                            | 默认分页大小          |

---

## 14. Android 原生层

### 14.1 [MainActivity.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/yourcompany/voicechat_app/MainActivity.kt)

标准 FlutterActivity，重写 `configureFlutterEngine()`（当前为空实现）。未来用于注册 `EventChannel` / `MethodChannel`。

### 14.2 [VoiceChatService.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/yourcompany/voicechat_app/VoiceChatService.kt)

前台 Service Stub。计划实现：

- `startForeground()` 通知
- `WakeLock` 持有（息屏保活）
- `MediaSession` 管理（蓝牙按键拦截）

当前仅返回 `START_STICKY`（被杀后自动重启）。

### 14.3 [VoiceChatAccessibilityService.kt](file:///d:/Repos/LLM/android/app/src/main/kotlin/com/yourcompany/voicechat_app/VoiceChatAccessibilityService.kt)

无障碍服务 Stub。策略 B 兜底方案——当 MediaSession 按键拦截失败时，通过无障碍服务拦截 `KEYCODE_HEADSETHOOK` 事件。

当前 `onKeyEvent()` 直接调用 `super`，未实现拦截逻辑。

### 14.4 构建配置

| 配置项           | 值                      | 说明         |
| ---------------- | ----------------------- | ------------ |
| `applicationId`  | `com.zlj.voicechat_app` | 应用 ID      |
| `minSdk`         | 26 (Android 8.0)        | 最低版本     |
| `targetSdk`      | 34 (Android 14)         | 目标版本     |
| `compileSdk`     | 34                      | 编译版本     |
| `kotlin_version` | 1.9.22                  | Kotlin 版本  |
| Gradle           | 8.2.1                   | AGP 版本     |
| Maven 镜像       | 阿里云                  | 加速依赖下载 |

---

## 15. 核心数据流

### 15.1 文字对话流程（当前已实现）

```
用户输入文字 → 点击发送
    │
    ▼
ChatScreen._sendMessage()
    │
    ├─ 校验 Project 存在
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

### 15.2 语音对话流程（计划中，未实现）

```
用户按蓝牙耳机键
    │
    ▼
VoiceChatService (前台 Service)
    │  MediaSession 拦截 KEYCODE_HEADSETHOOK
    │  EventChannel → Flutter
    ▼
RecordingProvider.startRecording()
    │  通过 MethodChannel 调用原生录音
    ▼
用户松开按键 → RecordingProvider.stopRecording()
    │
    ▼
AsrService.recognize(audioFilePath) → 返回文字
    │
    ▼
ChatProvider.sendMessage(content: recognizedText)
    │
    ├─ LLM 流式对话 (同文字流程)
    │
    └─ onDone → TtsService.speak(response)
```

### 15.3 VAD 免按键流程（计划中，未实现）

```
用户自然说话
    │
    ▼
WebRTC VAD (FFI, C 库) 持续检测音频流
    │  检测到人声开始 (VAD 返回 1)
    ▼
启动录音 (含 200ms 预缓冲)
    │
    ▼
用户停止说话 → 静默超时 1.5s → 停止录音
    │
    ▼
ASR → LLM → TTS (同按键模式后续流程)
```

---

## 16. 配置文件

### 16.1 [pubspec.yaml](file:///d:/Repos/LLM/pubspec.yaml)

**生产依赖**:
| 包名 | 版本 | 用途 |
|------|------|------|
| provider | ^6.1.0 | 状态管理 |
| go_router | ^14.0.0 | 声明式路由 |
| uuid | ^4.4.0 | UUID 生成 |
| path_provider | ^2.1.0 | 文件路径 |
| path | ^1.9.0 | 路径操作 |
| shared_preferences | ^2.2.0 | 本地 KV 存储 |
| dio | ^5.4.0 | HTTP 客户端 |
| intl | ^0.19.0 | 国际化/日期格式化 |

**开发依赖**:
| 包名 | 版本 | 用途 |
|------|------|------|
| flutter_test | SDK | Widget 测试 |
| flutter_lints | ^4.0.0 | Lint 规则 |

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

# 运行（需要连接 Android 设备或模拟器）
flutter run

# 构建 APK
flutter build apk --release
```

### 第三方服务账号

| 服务         | 用途    | 注册地址              |
| ------------ | ------- | --------------------- |
| DeepSeek     | LLM API | platform.deepseek.com |
| 讯飞开放平台 | ASR     | xfyun.cn              |

---

## 18. 当前实现状态

### Phase 0 完成度

| 模块                          | 状态    | 说明                               |
| ----------------------------- | ------- | ---------------------------------- |
| Flutter 项目初始化            | ✅ 完成 | 项目结构、依赖配置                 |
| go_router 路由                | ✅ 完成 | ShellRoute + 3 个页面              |
| Provider 状态管理             | ✅ 完成 | 4 个 Provider 全部注入             |
| ChatScreen UI                 | ✅ 完成 | 聊天气泡、流式输出、输入框         |
| ProjectListScreen UI          | ✅ 完成 | 创建/删除/切换 Project             |
| SettingsScreen UI             | ✅ 完成 | API Key 配置、模型选择、TTS 开关   |
| LlmService                    | ✅ 完成 | SSE 流式解析                       |
| AsrService                    | ✅ 完成 | 讯飞 API 封装（HMAC 需完善）       |
| TtsService                    | ⚠️ Stub | 待集成 flutter_tts                 |
| AppDatabase                   | ⚠️ Stub | 待集成 drift + build_runner        |
| MessageDao                    | ⚠️ Stub | 待集成 drift                       |
| ProjectDao                    | ⚠️ Stub | 待集成 drift                       |
| ChatRepository                | ✅ 完成 | 依赖 LlmService + MessageDao(Stub) |
| ProjectRepository             | ⚠️ Stub | 无持久化，返回空数据               |
| RecordingProvider             | ⚠️ Stub | 待集成 record 库                   |
| VoiceChatService (Kotlin)     | ⚠️ Stub | 待实现前台 Service                 |
| AccessibilityService (Kotlin) | ⚠️ Stub | 待实现按键拦截                     |
| 测试                          | ❌ 空   | test/ 目录为空                     |

### 关键待完成项

1. **drift 数据库集成**: 添加 drift 依赖 + build_runner，实现 DAO
2. **录音功能**: 集成 `record` 库，实现录音 Provider
3. **TTS 功能**: 集成 `flutter_tts`，替换 TtsService Stub
4. **Android 前台 Service**: 实现 WakeLock + MediaSession
5. **蓝牙按键拦截**: 实现策略 A (MediaSession) + 策略 B (AccessibilityService)
6. **测试**: Widget 测试、集成测试

---

## 19. 开发计划

### MVP Phase 规划

| Phase   | 内容                        | 预估时间 | 风险 |
| ------- | --------------------------- | -------- | ---- |
| Phase 0 | ✅ 项目初始化 + 基础 UI     | 2-3 天   | 低   |
| Phase 1 | 前台 Service + MediaSession | 4-6 天   | 中   |
| Phase 2 | 蓝牙按键拦截 (策略 A + B)   | 4-6 天   | 中   |
| Phase 3 | 录音 → ASR → LLM → TTS 链路 | 3-4 天   | 低   |
| Phase 4 | Project 系统                | 2-3 天   | 低   |
| Phase 5 | 息屏保活 + 白名单引导       | 2-3 天   | 低   |
| Phase 6 | 自测打磨 (按键模式)         | 5-7 天   | 中   |
| Phase 7 | VAD 免按键模式 (V0.2)       | 3-4 周   | 高   |

### 关键里程碑

```
Week 1:  Phase 0 ✅ — 项目初始化，文字聊天可用
Week 2:  Phase 1 — 前台 Service + MediaSession
Week 3-4: Phase 2 — 蓝牙按键拦截
Week 4-5: Phase 3 — 核心语音闭环
Week 5-6: Phase 4-5 — Project 系统 + 息屏保活
Week 6-7: Phase 6 — 自测打磨

Week 8-11: V0.2 — VAD 免按键模式
```

---

## 附录 A: 完整文件清单

| 文件                                                                                                                | 行数 | 说明               |
| ------------------------------------------------------------------------------------------------------------------- | ---- | ------------------ |
| [lib/main.dart](file:///d:/Repos/LLM/lib/main.dart)                                                                 | 70   | 入口 + DI          |
| [lib/app.dart](file:///d:/Repos/LLM/lib/app.dart)                                                                   | 103  | MaterialApp + 路由 |
| [lib/domain/models/message.dart](file:///d:/Repos/LLM/lib/domain/models/message.dart)                               | 49   | 消息模型           |
| [lib/domain/models/project.dart](file:///d:/Repos/LLM/lib/domain/models/project.dart)                               | 54   | 项目模型           |
| [lib/domain/models/settings.dart](file:///d:/Repos/LLM/lib/domain/models/settings.dart)                             | 66   | 设置模型           |
| [lib/data/models/deepseek_response.dart](file:///d:/Repos/LLM/lib/data/models/deepseek_response.dart)               | 55   | LLM 响应模型       |
| [lib/data/models/xunfei_asr_response.dart](file:///d:/Repos/LLM/lib/data/models/xunfei_asr_response.dart)           | 21   | ASR 响应模型       |
| [lib/data/repositories/chat_repository.dart](file:///d:/Repos/LLM/lib/data/repositories/chat_repository.dart)       | 75   | 对话仓库           |
| [lib/data/repositories/project_repository.dart](file:///d:/Repos/LLM/lib/data/repositories/project_repository.dart) | 24   | 项目仓库           |
| [lib/database/database.dart](file:///d:/Repos/LLM/lib/database/database.dart)                                       | 7    | 数据库 Stub        |
| [lib/database/tables.dart](file:///d:/Repos/LLM/lib/database/tables.dart)                                           | 47   | 表定义             |
| [lib/database/daos/message_dao.dart](file:///d:/Repos/LLM/lib/database/daos/message_dao.dart)                       | 26   | 消息 DAO Stub      |
| [lib/database/daos/project_dao.dart](file:///d:/Repos/LLM/lib/database/daos/project_dao.dart)                       | 35   | 项目 DAO Stub      |
| [lib/providers/chat_provider.dart](file:///d:/Repos/LLM/lib/providers/chat_provider.dart)                           | 111  | 对话状态管理       |
| [lib/providers/project_provider.dart](file:///d:/Repos/LLM/lib/providers/project_provider.dart)                     | 65   | 项目状态管理       |
| [lib/providers/recording_provider.dart](file:///d:/Repos/LLM/lib/providers/recording_provider.dart)                 | 31   | 录音状态管理 Stub  |
| [lib/providers/settings_provider.dart](file:///d:/Repos/LLM/lib/providers/settings_provider.dart)                   | 45   | 设置状态管理       |
| [lib/services/llm_service.dart](file:///d:/Repos/LLM/lib/services/llm_service.dart)                                 | 92   | LLM API 封装       |
| [lib/services/asr_service.dart](file:///d:/Repos/LLM/lib/services/asr_service.dart)                                 | 92   | ASR API 封装       |
| [lib/services/tts_service.dart](file:///d:/Repos/LLM/lib/services/tts_service.dart)                                 | 16   | TTS Stub           |
| [lib/screens/chat_screen.dart](file:///d:/Repos/LLM/lib/screens/chat_screen.dart)                                   | 248  | 对话页面           |
| [lib/screens/project_list_screen.dart](file:///d:/Repos/LLM/lib/screens/project_list_screen.dart)                   | 189  | 项目列表页面       |
| [lib/screens/settings_screen.dart](file:///d:/Repos/LLM/lib/screens/settings_screen.dart)                           | 229  | 设置页面           |
| [lib/widgets/app_drawer.dart](file:///d:/Repos/LLM/lib/widgets/app_drawer.dart)                                     | 159  | 侧边抽屉           |
| [lib/widgets/chat_bubble.dart](file:///d:/Repos/LLM/lib/widgets/chat_bubble.dart)                                   | 115  | 聊天气泡           |
| [lib/utils/constants.dart](file:///d:/Repos/LLM/lib/utils/constants.dart)                                           | 13   | 常量               |

## 附录 B: 类关系图

```
┌──────────────────────────────────────────────────────────┐
│                     main.dart                            │
│              VoiceChatAppProvider                        │
│                                                          │
│  MultiProvider(                                          │
│    SettingsProvider ─── SharedPreferences                │
│        │ └── LlmService(apiKey)                          │
│        │                                                 │
│    ProjectProvider ─── ProjectRepository                 │
│        │              └── ProjectDao ─── AppDatabase     │
│        │                                                 │
│    ChatProvider ─── ChatRepository                       │
│        │   ├── LlmService(apiKey)                        │
│        │   └── MessageDao ─── AppDatabase                │
│        │                                                 │
│    RecordingProvider                                     │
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
