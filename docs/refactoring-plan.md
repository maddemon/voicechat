# VoiceChat App 代码重构计划

> 生成日期：2026-05-22（v3 修订版）
> 分析范围：lib/ 下 128 个 Dart 源文件
> 评估维度：单一职责 / 代码重复 / 性能优化

---

## 零、基线验证（Step 0）

在执行任何重构前，先建立量化基线：

```bash
# 1. 测试基线
flutter test                    # 记录通过/失败数

# 2. 静态分析基线
flutter analyze                 # 确认零告警，记录当前 info/warning 数

# 3. 性能基线（真机/Profile 模式）
#    - 流式对话期间：记录 FPS、每帧耗时（Flutter DevTools → Performance overlay）
#    - 录音期间：记录 FPS
#    - 语音对话全流程：idle→listening→recording→processing→speaking→idle 的帧率
```

后续每个 Phase 完成后对比基线数据，量化改善。

---

## 一、总体评估

| 维度 | 评分 (1-5) | 现状概述 |
|------|-----------|---------|
| 单一职责 | ⭐ | GetIt 绕过 DI 系统性缺陷（13处）；Orchestrator/ChatStreamMixin 职责严重过载；SearchService 实例状态不同步 Bug |
| 代码重复 | ⭐⭐⭐ | buildContextMessages 完全重复；ErrorHandler 模式重复 6 处；SettingsProvider update 模式重复 13 处 |
| 性能优化 | ⭐⭐ | 高频 notify()/notifyListeners；VoiceComposer 录音期间冗余重建；流式期间顶层 setState 全量重建 |

---

## 二、维度一：单一职责（SRP）违反分析

### 🔴 P0 — GetIt 绕过 DI 的系统性缺陷（16 处调用点，12 处函数级）

计划 v1 仅捕获了 `ProjectProvider → DocumentService` 一处。全局扫描发现 16 处调用点（12 个独立函数）中非 injection.dart 文件的 `getIt` / `GetIt.instance` 调用：

| # | 位置 | 调用者层 | 获取目标 | 严重度 | 说明 |
|---|------|---------|---------|--------|------|
| 1 | voice_chat_orchestrator.dart:721 | Provider | `getIt<ProjectProvider>()` | P0 | 同一类内 bindProviders 与 getIt 两套 DI 方式并存 |
| 2 | voice_chat_orchestrator.dart:745 | Provider | `getIt<ProjectProvider>()` | P0 | 同上 |
| 3 | voice_chat_orchestrator.dart:765 | Provider | `getIt<ChatRepository>()` | P0 | 同上 |
| 4 | voice_chat_orchestrator.dart:857 | Provider | `getIt<ProjectProvider>()` | P0 | 同上 |
| 5 | voice_chat_orchestrator.dart:876 | Provider | `getIt<ProjectProvider>()` | P0 | 同上 |
| 6 | voice_chat_orchestrator.dart:962 | Provider | `getIt<MemoryService>()` | P0 | 同上 |
| 7 | chat_stream.dart:92 | Repository | `GetIt.instance<DocumentService>()` | P0 | buildContext 内 GetIt 拉取 Service，不可 mock |
| 8 | chat_stream.dart:181 | Repository | `GetIt.instance<DocumentService>()` | P0 | chatStreamWithTools 内同上 |
| 9 | chat_stream.dart:186 | Repository | `GetIt.instance<MemoryService>()` | P0 | Repository 内 GetIt 拉取 Service，不可 mock |
| 10 | chat_stream.dart:204 | Repository | `GetIt.instance<ChatDao>()` | P0 | Repository 内 GetIt 拉取 DAO，绕过构造注入 |
| 11 | memory_service.dart:147,180,330,377 | Service | `getIt<EmbeddingService>()` | P1 | Service 内 GetIt 拉取 Service（4 处调用点） |
| 12 | app_sidebar.dart:67,224,620 | Widget | `GetIt.instance<DocumentService>()` | P1 | Widget 绕过 Provider 直接调 Service（3 处调用点） |
| 13 | project_detail_screen.dart:55 | Screen | `GetIt.instance<DocumentService>()` | P1 | Screen 绕过 Provider 直接调 Service |
| 14 | project_provider.dart:147,148 | Provider | `GetIt.instance<DocumentService>()` | P1 | 已在 v1 捕获 |
| 15 | chat_message_list.dart:397 | Widget | `getIt<MemoryService>()` | P1 | 已在 v1 捕获 |
| 16 | embedding_config_card.dart:197 | Widget | `getIt<SettingsProvider>()` | P2 | Widget 获取 Provider |

**最严重：#7-#10（ChatStreamMixin Repository 层）**

`chatStreamWithTools` 方法（chat_stream.dart:156-318）和 `buildContext` 方法内部通过 `GetIt.instance` 直接拉取 `DocumentService`、`MemoryService`、`ChatDao` 三个依赖，完全绕过了构造注入。这使得：
- **单元测试不可能**：无法 mock 这些 GetIt 获取的服务
- **依赖关系隐式**：从构造函数签名无法看出真实依赖
- **初始化顺序耦合**：代码行为依赖 GetIt 全局容器的注册顺序

**最严重：#1-#6（VoiceChatOrchestrator 双 DI 模式）**

Orchestrator 通过 `bindProviders()` 声明依赖注入（第 88 行），但 `_handleSwitchProject`（第 721 行）、`_resolveProjectSwitch`（第 745 行）、`_matchProjectByLlm`（第 765 行）、`_startVoiceRecording`（第 857 行）、`_processAsrResult`（第 876 行）中又直接调用 `getIt<ProjectProvider>()`、`getIt<ChatRepository>()`，`_autoGenerateMemory`（第 962 行）调用 `getIt<MemoryService>()`。同一个类内部出现两套依赖获取方式——代码行为依赖隐式的全局状态顺序，比"职责过载"更危险。

**重构方案**：
1. Repository 层：将 GetIt 获取的依赖改为构造函数参数
2. Provider 层：将 GetIt 获取的依赖改为 bindProviders 参数或构造函数注入
3. Widget 层：改为通过 Provider 暴露的方法访问
4. 全局：在 injection.dart 中统一注册，禁止非 injection.dart 文件使用 `getIt`/`GetIt.instance`（通过 lint 规则 enforce）

---

### 🔴 P0 — SearchService 被创建 2 个独立实例（潜在状态不同步 Bug）

**创建位置**：
- `injection.dart:103` → `ToolExecutor(searchService: SearchService(), ...)`
- `chat_repository.dart:42` → `ChatStreamMixin(searchService: SearchService(), ...)`

**问题**：`SearchService` 有 `hasApiKey` 和 `updateConfig` 等实例状态。API Key 更新只更新了 `ChatRepository.updateSearchConfig()` → `ChatStreamMixin._searchService`，而 `ToolExecutor._searchService` 不会感知。反之亦然。这是一个**潜在的状态不一致 Bug**。

**重构方案**：在 injection.dart 中创建唯一 `SearchService` 单例，注入到 ToolExecutor 和 ChatRepository：

```dart
getIt.registerSingleton<SearchService>(SearchService());
getIt.registerSingleton<ToolExecutor>(
  ToolExecutor(searchService: getIt<SearchService>(), ...),
);
getIt.registerSingleton<ChatRepository>(
  ChatRepository(searchService: getIt<SearchService>(), ...),
);
```

---

### 🔴 P0 — VoiceChatOrchestrator 职责过载

**文件**: `lib/providers/voice_chat_orchestrator.dart`（~900 行）

**当前承担的职责**（共 7 项）：

| # | 职责 | 应属于的层 | 证据 |
|---|------|-----------|------|
| 1 | 对话状态机管理 | Provider ✅ | `ConversationMode` 枚举切换 |
| 2 | 直接操作 ChatProvider 内部状态 | ❌ 违反封装 | 设置 `currentChat`、`currentStreamingContent` |
| 3 | 直接调用 ChatRepository 方法 | ❌ Provider 不应直接调 Repository | `repo.saveUserMessage()`、`repo.chatStream()`、`repo.generateTitle()` |
| 4 | 管理 LLM 流式订阅 | ❌ 应由 ChatProvider 管理 | `_llmSubscription` 的创建/取消 |
| 5 | 记忆自动生成 | ❌ 业务逻辑不应在 Provider | `_autoGenerateMemory()` |
| 6 | 项目切换 + 模糊匹配 | ❌ 应由 Service/Provider 处理 | `_handleSwitchProject()`、`_fuzzyMatchProject()` |
| 7 | TTS 播报控制 | ⚠️ 可接受但耦合高 | `_ttsProvider?.speak()`、`_ttsProvider?.stop()` |

**重构方案**：

```
VoiceChatOrchestrator（状态机协调，~200行）
├── VoiceChatStateMachine    → 纯状态机逻辑（模式切换、转换守卫）
├── VoiceChatLlmHandler      → LLM 调用/流式订阅（委托 ChatProvider）
├── VoiceChatMemoryHandler   → 记忆自动生成（委托 MemoryService）
├── VoiceChatProjectHandler  → 项目切换/模糊匹配（委托 ProjectProvider）
└── TtsPlaybackController    → TTS 播报编排（委托 TtsProvider）
```

**消费者迁移影响**：当前消费方只监听 1 个 `VoiceChatOrchestrator` Provider，拆分后需同时监听 3-5 个 Provider。`ConversationMode` 保留在 Orchestrator 中作为唯一真相源，子模块通过回调请求状态切换。

---

### 🟡 P1 — ChatStreamMixin.chatStreamWithTools 职责过载（160+ 行单方法）

**文件**: `lib/data/repositories/chat_repository/chat_stream.dart:156-318`

该方法承担了 7 项职责：
1. 文档索引构建（GetIt 调用 DocumentService）
2. 记忆上下文检索（GetIt 调用 MemoryService）
3. 跨对话摘要获取（GetIt 调用 ChatDao）
4. Context budget 计算与裁剪
5. 消息上下文组装
6. Tool 定义获取与过滤
7. 多轮 Tool Calling 循环（最多 5 轮）

**重构方案**：提取为独立的 `ConversationContextBuilder`（负责 1-5）和让 `chatStreamWithTools` 仅负责 6-7（流式对话编排）。`ConversationContextBuilder` 的依赖通过构造函数注入。

---

### 🟡 P1 — VoiceComposer 包含录音业务逻辑

**文件**: `lib/widgets/voice_composer.dart:129-152`

长按录音的完整手势逻辑（down → move → end + 上滑取消判定）存在于 Widget 中，直接调用 `RecordingProvider.setCancelling()`、`cancelRecording()` 等状态操作。这属于 View 层包含业务逻辑。

**重构方案**：将手势判定逻辑提取到 `RecordingGestureController`（可测试的纯逻辑类），VoiceComposer 仅处理手势事件的转发。

---

### 🟡 P1 — AppSidebar 维护 Provider 数据的本地副本

**文件**: `lib/widgets/app_sidebar.dart:52-63`

`_loadData()` 将 `chatProvider.chats` 拷贝到本地 `_allChats`，之后重命名/删除都手动维护本地列表和 Provider 的同步。`_loadDocuments` 直接通过 `GetIt.instance<DocumentService>()` 获取数据。这造成状态的双重管理。

**重构方案**：不维护本地 `_allChats` 副本，直接通过 `Consumer<ChatProvider>` 从 Provider 读取 chats。文档列表也通过 Provider 获取。

---

### 🟡 P1 — ProjectProvider / ChatScreen / ChatMessageList 跨层调用（v1 已捕获）

同 v2 版，不再赘述。

---

### 🟢 P2 — ChatStreamingMixin 封装不足

同 v2 版。

---

## 三、维度二：代码重复分析

### 🔴 P0 — buildContextMessages / buildApiContextMessages 完全重复

同 v2 版（~65 行重复代码）。

---

### 🟡 P1 — ErrorHandler 模式在 ChatMessagesMixin 中重复 6 次

**文件**: `lib/providers/chat_provider/chat_messages_mixin.dart`

`loadChats`（第55行）、`searchChats`（第66行）、`loadMessages`（第113行）、`sendMessage`（两处：第271行和第277行）、`sendAudioMessage`（第305行）——共 6 处都使用相同模式：

```dart
errorMessage = ErrorHandler.handleError(e, stackTrace);
state = ChatState.error;
notify();
```

**重构方案**: 提取为 `void _handleError(Object e, StackTrace st)` 内部方法。

**预估削减**: ~18 行。

---

### 🟡 P1 — ChatScreen 中 updateStreamingPlaceholder 为 override 覆写

同 v2 版（非独立拷贝，差异仅在 `authorId` 和滚动方法，重构方案为让 mixin 接受 `agentId` 抽象 getter）。

---

### 🟡 P1 — API Key 检查逻辑重复

同 v2 版。

---

### 🟢 P2 — SettingsProvider 13 个 update 方法模式重复

**文件**: `lib/providers/settings_provider.dart:37-122`

每个 `updateXxx` 方法都是相同模式：clamp（部分有）→ copyWith → persist → notifyListeners。

**重构方案**: 提取泛型更新方法：

```dart
Future<void> _updateField(AppSettings Function(AppSettings) updater) async {
  _settings = updater(_settings);
  await _persistSettings();
  notifyListeners();
}
// 使用：
Future<void> updateDeepThinkingEnabled(bool enabled) =>
    _updateField((s) => s.copyWith(deepThinkingEnabled: enabled));
Future<void> updateInterruptDelay(int ms) =>
    _updateField((s) => s.copyWith(interruptDelayMs: ms.clamp(100, 1000)));
```

**预估削减**: ~40 行。

---

### 🟢 P2 — ToolExecutor 中 Simple/DocumentChange 方法对重复

**文件**: `lib/services/tool_executor.dart:203-241`

`_createDocumentSimple` 与 `_createDocument` 核心逻辑完全一致（创建文档 → 添加到项目），前者返回纯文本，后者返回 `ToolExecutionResult` 含 `DocumentChange`。同样存在于 `_summarizeToDocument` / `_summarizeToDocumentSimple`。

**重构方案**: `_createDocumentSimple` 调用 `_createDocument` 后提取 `.result`。

---

### 🟢 P2 — AppSidebar 中 rename/delete dialog 模式重复

**文件**: `lib/widgets/app_sidebar.dart`

`_renameChat`、`_deleteChat`、`_renameDocument`、`_deleteDocument` 都包含相似的 AlertDialog 构建模式。

**重构方案**: 提取通用 `confirmDialog` / `inputDialog` 构建器。

---

### 🟢 P2 — scrollToBottom 模式重复

同 v2 版。

---

## 四、维度三：性能优化分析

### 🔴 P0 — VoiceComposer 录音期间被 RecordingProvider 触发冗余重建

**文件**: `lib/widgets/voice_composer.dart:158`

`context.watch<RecordingProvider>()` 获取 `isRecording`。录音期间 `RecordingProvider` 每 100ms 通知一次振幅变化，导致整个 VoiceComposer（包括 `_buildNormalMode → Stack → Opacity → VoiceButton + TextInputWidget`）每 100ms 重建一次。**而录音期间 VoiceComposer 只是一个 height:0 的容器**。

**重构方案**: 用 `Selector<RecordingProvider, bool>` 仅监听 `isRecording` 变化，振幅只在 `VoiceRecordingOverlay` 中监听：

```dart
// Before:
final recordingProvider = context.watch<RecordingProvider>();
final isRecording = recordingProvider.isRecording;

// After:
final isRecording = context.select<RecordingProvider, bool>(
  (p) => p.isRecording,
);
```

---

### 🔴 P0 — RecordingProvider 每 100ms 全局 notifyListeners

**文件**: `lib/providers/recording_provider.dart:140-148`

同 v2 版。推荐方案 C（`ValueNotifier<double>`），但需注意消费方迁移成本（从 `provider.currentAmplitude` 改为 `provider.amplitudeNotifier` 或保留兼容 getter）。

---

### 🔴 P0 — 打字动画每 30ms 调用 notify()

**文件**: `lib/providers/chat_provider/chat_streaming_mixin.dart:144-186`

同 v2 版。术语澄清：调用 `notify()`（mixin 抽象方法），最终映射到宿主类 `notifyListeners()`。

**实际瓶颈分析**：LLM 每秒产出 ~30 token 时，字符到达间隔约 33ms，与 Timer 间隔匹配。批量 3-5 个字符后，Timer 间隔不变但每 tick 一次性放出 3-5 个字符，`notify()` 调用频率从 ~33Hz 降至 ~10Hz。

---

### 🟡 P1 — 流式期间 ChatScreen 每个 token 触发 setState

**文件**: `lib/screens/chat/chat_streaming_mixin.dart:57-58`

同 v2 版。这是流式期间 UI 卡顿的主要瓶颈——`setState` 触发 `_ChatScreenState` 整棵 Widget 树重建。

---

### 🟡 P1 — VoiceChatOrchestrator 28 处 notifyListeners

同 v2 版。应与 Task 1.4（Orchestrator 拆分）合并执行。

---

### 🟡 P1 — AppSidebar 的 _loadData() 触发重复数据加载

**文件**: `lib/widgets/app_sidebar.dart:52-63`

每次改名/删除后调用 `_loadData()` 重新加载全部数据，但 Provider 已更新数据源，不需要重新查询数据库。

**重构方案**: 不维护本地 `_allChats` 副本，直接通过 `Consumer<ChatProvider>` 从 Provider 读取。

---

### 🟡 P1 — RecentChatList 的 didChangeDependencies 模式脆弱

**文件**: `lib/widgets/recent_chat_list.dart:25-28`

使用 `didChangeDependencies` + `_isLoading` 守卫做一次性加载。`didChangeDependencies` 可能在父 Widget 重建时多次调用。

**重构方案**: 改用 `initState` + `addPostFrameCallback` 或 `FutureBuilder`。

---

### 🟢 P2 — ThinkingPanel Map 状态导致整列表重建

同 v2 版。

---

### 🟢 P2 — EmbeddingConfigCard 临时创建 EmbeddingService 实例

**文件**: `lib/screens/settings/embedding_config_card.dart:197-203`

每次测试连接都 `new` 一个 `EmbeddingService` 对象（创建新的 HTTP client），然后被丢弃。

**重构方案**: 复用 DI 容器中的实例，或提取 `testConnection` 为 EmbeddingService 的静态方法复用 client。

---

### 🟢 P2 — 缺少 const 优化

同 v2 版。

---

## 五、重构执行计划

### 任务依赖关系

```
Step 0（基线验证）
  ↓
1.1（合并重复函数）  ← 独立
1.2（ValueNotifier 振幅）  ─┐
1.3（批量输出模式）  ──────┤← 1.4 的前置条件
                            ↓
1.4（Orchestrator 拆分 + 通知分拆合并执行）
1.5（SearchService 单例统一）  ← 独立，但应先于 2.6（ChatStreamMixin DI 修复）
1.6（VoiceComposer Selector 修复）  ← 独立
```

---

### Phase 0：基线验证（预计 0.5 天）

| 序号 | 任务 | 产出 |
|------|------|------|
| 0.1 | 运行 `flutter test` 记录测试基线 | 通过数/失败数 |
| 0.2 | 运行 `flutter analyze` 确认零告警 | info/warning 数 |
| 0.3 | Profile 模式真机录制性能基线 | 流式/录音/全流程 FPS 数据 |

---

### Phase 1：紧急修复（P0，预计 5-7 天）

| 序号 | 任务 | 维度 | 影响范围 | 风险 | 前置 |
|------|------|------|---------|------|------|
| 1.1 | 合并 `buildContextMessages` / `buildApiContextMessages` 为统一构建器 | 重复 | message.dart + 调用方 | 低 | 无 |
| 1.2 | `RecordingProvider` 振幅改用 `ValueNotifier<double>` | 性能 | recording_provider + 消费方 | 低 | 无 |
| 1.3 | 打字动画通知改为 `ValueNotifier` + 批量输出 | 性能 | chat_streaming_mixin + 消费方 | 中 | 无 |
| 1.4 | 拆分 `VoiceChatOrchestrator` 为 5 个子模块，**同时**将 28 处 `notifyListeners` 分配到各子模块独立 `ChangeNotifier` | 职责+性能 | orchestrator + 所有消费方 | 高 | 1.2, 1.3 |
| 1.5 | SearchService 改为 injection.dart 单例，消除 2 个独立实例的状态不同步 Bug | 职责 | injection.dart + chat_repository + tool_executor | 中 | 无 |
| 1.6 | VoiceComposer 改用 `Selector<RecordingProvider, bool>` 仅监听 `isRecording` | 性能 | voice_composer.dart | 低 | 无 |

---

### Phase 2：分层合规修复（P1，预计 7-10 天）

| 序号 | 任务 | 维度 | 影响范围 | 风险 |
|------|------|------|---------|------|
| 2.1 | **ChatStreamMixin DI 修复**：将 `GetIt.instance<DocumentService/MemoryService/ChatDao>` 改为构造函数注入 | 职责 | chat_stream.dart + chat_repository.dart + injection.dart | 中 |
| 2.2 | **ChatStreamMixin 职责拆分**：提取 `ConversationContextBuilder`（文档索引/记忆/摘要/budget），`chatStreamWithTools` 仅保留流式编排 | 职责 | chat_stream.dart + 新文件 | 中 |
| 2.3 | **VoiceChatOrchestrator DI 修复**：将 `getIt<ProjectProvider/ChatRepository/MemoryService>` 改为 bindProviders 参数 | 职责 | voice_chat_orchestrator.dart | 中 |
| 2.4 | 创建 `DocumentRepository`，消除 ProjectProvider/AppSidebar/ProjectDetailScreen 对 DocumentService 的直接 GetIt 调用 | 职责 | 多文件 | 中 |
| 2.5 | 将 `recognizeFile` 积入 `VoiceChatOrchestrator`，ChatScreen 不再直接调 Service | 职责 | chat_screen.dart | 低 |
| 2.6 | 将 `addFavorite` 积入 `ChatProvider`，Widget 不再直接调 MemoryService | 职责 | chat_message_list.dart | 低 |
| 2.7 | MemoryService：将 `getIt<EmbeddingService>()` 改为构造函数注入 | 职责 | memory_service.dart + injection.dart | 低 |
| 2.8 | **UI 层** `ChatStreamingMixin`（`lib/screens/chat/chat_streaming_mixin.dart`）接受 `agentId` 抽象 getter，消除 ChatScreen 中的 override | 重复 | screens/chat/chat_streaming_mixin + chat_screen | 低 |
| 2.9 | 提取 `_ensureApiKey()` 消除 ChatScreen 中 API Key 检查重复 | 重复 | chat_screen.dart | 低 |
| 2.10 | 流式期间移除 UI 层 `setState`，改为 `chatController.updateMessage()` 或 `ValueNotifier` 驱动 | 性能 | chat_streaming_mixin (UI) | 中 |
| 2.11 | AppSidebar：移除本地 `_allChats` 副本，改用 `Consumer<ChatProvider>` 直读 | 职责+性能 | app_sidebar.dart | 中 |
| 2.12 | VoiceComposer：提取 `RecordingGestureController`，Widget 仅转发手势事件 | 职责 | voice_composer.dart + 新文件 | 低 |

---

### Phase 3：质量提升（P2，预计 4-6 天）

| 序号 | 任务 | 维度 | 影响范围 | 风险 |
|------|------|------|---------|------|
| 3.1 | ChatStreamingMixin 封装内部状态，移除公开 getter/setter | 职责 | chat_streaming_mixin.dart | 中 |
| 3.2 | ThinkingPanel 展开状态局部化 | 性能 | chat_message_list.dart | 低 |
| 3.3 | ChatMessagesMixin 提取 `_handleError` 消除 6 处重复 | 重复 | chat_messages_mixin.dart | 低 |
| 3.4 | SettingsProvider 提取 `_updateField` 泛型方法 | 重复 | settings_provider.dart | 低 |
| 3.5 | ToolExecutor 合并 Simple/DocumentChange 方法对 | 重复 | tool_executor.dart | 低 |
| 3.6 | AppSidebar 提取通用 dialog 构建器 | 重复 | app_sidebar.dart | 低 |
| 3.7 | 提取 `scrollToBottom` 到工具函数 | 重复 | chat_screen + mixin | 低 |
| 3.8 | RecentChatList 改用 `initState` + `addPostFrameCallback` | 性能 | recent_chat_list.dart | 低 |
| 3.9 | EmbeddingConfigCard 复用 DI 容器中的 EmbeddingService | 性能 | embedding_config_card.dart | 低 |
| 3.10 | 全局 `dart fix --apply` 补充 const | 性能 | 全局 | 低 |
| 3.11 | 添加 GetIt 使用 lint 规则，禁止非 injection.dart 使用 getIt | 质量 | analysis_options.yaml | 低 |
| 3.12 | 补充单元测试覆盖重构涉及的核心逻辑 | 质量 | test/ | 低 |

---

## 六、风险与注意事项

1. **VoiceChatOrchestrator 拆分风险最高**：状态机转换间有隐式依赖。`ConversationMode` 保持在 Orchestrator 中作为唯一真相源，子模块通过回调请求状态切换。**消费者端改动量大**：所有监听 `VoiceChatOrchestrator` 的 Widget 需同时监听 3-5 个子 Provider。拆分后补充集成测试覆盖所有 ConversationMode 转换路径。

2. **ChatStreamMixin DI 修复是最不可回避的技术债**：当前 `chatStreamWithTools` 内部 GetIt 拉取 3 个依赖，**使该 Repository 方法不可测试**。修复需同时调整 `ChatRepository` 构造函数和 `injection.dart` 注册逻辑。

3. **SearchService 状态不同步是潜在 Bug**：应作为 Phase 1 最高优先级修复，因为用户在设置中更新搜索 API Key 后，ToolExecutor 的搜索可能失败而 ChatStreamMixin 的搜索正常，反之亦然。

4. **`notify()` vs `notifyListeners()` 搜索注意**：`ChatStreamingMixin` 中调用 `notify()`（mixin 抽象方法），而非 `notifyListeners()`。搜索所有通知调用点时需同时匹配两者。

5. **性能重构需真机验证体感**：每个 Phase 完成后与 Phase 0 基线对比帧率。

6. **分层修复需保持向后兼容**：Provider 公开 API 的变更逐步进行，先新增方法再废弃旧方法。

7. **每个 Phase 完成后执行**：`dart format . && flutter analyze && flutter test` 确保不引入回归。

---

## 七、预期收益

| 指标 | 当前 | 重构后 | 量化依据 |
|------|------|--------|---------|
| Orchestrator 行数 | ~900 | ~200（+ 5 子模块各 ~100-150） | 职责拆分 |
| GetIt 绕过 DI 调用数 | 16 处 | 0 处（lint 禁止） | 构造注入 + lint |
| SearchService 实例数 | 2（状态可能不同步） | 1（单例） | Bug 修复 |
| chatStreamWithTools 行数 | 160+ | ~80（流式编排）+ ~80（ContextBuilder） | 职责拆分 |
| 重复代码行数 | ~65+18+40+25 ≈ 148 行 | ~0 行 | 合并构建器 + 提取方法 |
| 流式 `notify()` 频率 | ~33Hz | ~10Hz | 批量 3 grapheme/tick |
| 流式 UI 重建范围 | 整棵 `_ChatScreenState` 树 | 仅流式消息区域 | 移除顶层 setState |
| 录音期间 VoiceComposer 重建 | 100ms/次（全局） | 仅 `isRecording` 变化时 | Selector |
| 录音期间振幅通知范围 | 全局 10Hz | 仅振幅 Widget | ValueNotifier |
| MVVM 分层违反数 | 16 处 GetIt + 4 处跨层调用 | 0 处 | 全部修复 |
