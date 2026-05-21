# P2：记忆系统

> 依赖：无 | 前置：现有 Chat/Message 表 + chatSummary 机制
> 数据库迁移：v7 → v8 | 预估新增文件：6 | 预估修改文件：6

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 5 章（记忆系统）+ 收藏即记忆小节
- **步骤必须按序执行**：Step 1→2→3→4→5→6→7→8→9→10
- **Step 7-8-9 可并行**：UI/触发/噪声控制互不依赖
- **关键现有代码**：
  - `lib/database/database.dart` — schemaVersion 为 P1 完成后的版本
  - `lib/data/repositories/chat_repository/chat_stream.dart` — _executeToolCall() 当前处理 read_document / web_search / create_document / update_document / list_documents / summarize_to_document
  - `lib/data/repositories/chat_repository/chat_summary.dart` — 已有摘要生成逻辑，记忆生成可复用其 LLM 调用模式
  - `lib/providers/voice_chat_orchestrator.dart` — _onLlmStreamComplete() 是 debounce 实现位置
- **前置产出**：ChatStreamMixin 构造函数已有 DocumentService, DiffService（P0），_executeToolCall() 已有文档工具分支（P0）

---

## 目标

建立长期记忆系统，支持跨主题记忆检索，为主动上下文注入（P3）提供数据来源。

---

## 步骤清单

### Step 1：Memories 表定义

**文件**：`lib/database/tables.dart`（修改）

```dart
@DataClassName('MemoryRow')
class Memories extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().named('project_id').nullable()();
  TextColumn get type => text()(); // profile/fact/preference/summary/insight/favorite
  TextColumn get content => text()();
  TextColumn get keywords => text().nullable()();
  TextColumn get source => text()(); // chat_summary / user_note / document / user_favorite
  TextColumn get sourceId => text().named('source_id').nullable()();
  TextColumn get embeddingJson => text().named('embedding_json').nullable()();
  RealColumn get importance => real().withDefault(const Constant(0.5))();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get lastAccessedAt => dateTime().named('last_accessed_at')();
  Set<Column> get primaryKey => {id};
}
```

**迁移**：schema version +1，创建 Memories 表。

### Step 2：MemoryDao

**文件**：`lib/database/daos/memory_dao.dart`（新建）

```dart
class MemoryDao {
  Future<void> create(MemoriesCompanion memory);
  Future<List<MemoryRow>> getByProjectId(String projectId);
  Future<List<MemoryRow>> search(String query, {String? projectId, int limit = 5});
  // LIKE 搜索：content LIKE '%query%' OR keywords LIKE '%query%'
  Future<List<MemoryRow>> searchGlobal(String query, {int limit = 5});
  Future<List<MemoryRow>> getRecent(String? projectId, {int limit = 10});
  Future<void> deleteBySource(String source, String sourceId);
  Future<void> deleteById(String id);
  Future<void> updateImportance(String id, double importance);
  Future<void> updateLastAccessedAt(String id);
}
```

### Step 3：Memory 领域模型

**文件**：`lib/domain/models/memory.dart`（新建）

```dart
class Memory {
  final String id;
  final String? projectId;
  final String type;
  final String content;
  final String? keywords;
  final String source;
  final String? sourceId;
  final double importance;
  final DateTime createdAt;
  final DateTime lastAccessedAt;
}
```

### Step 4：MemoryService

**文件**：`lib/services/memory_service.dart`（新建）

**核心方法**：
- generateMemory(chatId, chatSummary, projectId) → 调 LLM 提取记忆+关键词
- storeMemories(projectId, memories, source, sourceId) → 批量写入
- search(projectId, query) → 调 MemoryDao.search
- searchGlobal(query) → 调 MemoryDao.searchGlobal
- addFavorite(projectId, content, keywords) → 收藏即记忆
- forgetBySource(source, sourceId) → 按来源删除

**记忆生成 Prompt**：
```
从以下对话中提取值得长期记住的关键信息。
每条信息一行，格式：内容 | 关键词1,关键词2,关键词3

对话摘要：{chatSummary}
最近对话：{recentMessages}
```

### Step 5：search_memory Tool

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`（修改）

新增 search_memory 工具定义和执行分支。

### Step 6：add_to_favorites Tool

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`（修改）

新增 add_to_favorites 工具定义和执行分支。
- 调用 MemoryService.addFavorite()
- 存入 Memories 表（type: insight, source: user_favorite）

### Step 7：收藏 UI

**文件**：
- `lib/widgets/chat_bubble.dart`（修改）— 消息旁增加收藏按钮（播放/复制/收藏）
- `lib/screens/favorites_screen.dart`（新建）— 收藏夹页面
- 收藏夹：按 Project 分组，支持搜索，可导出 Markdown

### Step 8：自动记忆生成触发

**文件**：`lib/providers/voice_chat_orchestrator.dart`（修改）

**触发策略**（防并发）：
- debounce 方案：对话结束后 3 秒无新输入才触发
- 或：只在退出对话模式 / 切换话题时触发
- 每 5 轮对话触发一次（而非每轮）

**debounce 具体实现位置**：`VoiceChatOrchestrator._onLlmStreamComplete()`

```dart
Timer? _memoryGenerationTimer;

void _onLlmStreamComplete() {
  // ... 现有逻辑（TTS播报等）

  // 启动 debounce timer，3 秒后触发记忆生成
  _memoryGenerationTimer?.cancel();
  _memoryGenerationTimer = Timer(const Duration(seconds: 3), () {
    _autoGenerateMemory();
  });
}

// 每次 ASR 有新输入时重置 timer（在 _onAsrResult 中）
void _onAsrResult(String text) {
  _memoryGenerationTimer?.cancel(); // 重置 debounce
  // ... 现有逻辑
}

void _autoGenerateMemory() async {
  // 检查轮数是否达到触发条件（每 5 轮）
  // 达到 → 异步调 MemoryService.generateMemory()
  // 生成结果写入 Memories 表
}
```

**退出对话模式时兜底**：`_stopConversation()` 中取消 timer 并立即触发一次记忆生成（确保最后几轮不丢失）。

### Step 9：记忆噪声控制

- 记忆设 TTL：30 天未被检索（lastAccessedAt）→ importance 自动降为 0.3
- 注入时只取 importance > 0.5 的条目
- 设置页提供"查看/管理记忆"入口

### Step 10：DI 注册

**文件**：`lib/injection.dart`（修改）

```dart
getIt.registerSingleton<MemoryDao>(MemoryDao(getIt<AppDatabase>()));
getIt.registerSingleton<MemoryService>(MemoryService(
  memoryDao: getIt<MemoryDao>(),
  // 不直接注入 LlmService！apiKey 运行时可能变更
  // 通过回调获取当前有效的 LlmService
  llmCall: (messages) => getIt<ChatRepository>().callLlmSync(messages),
));
```

**MemoryService 不直接持有 LlmService**：

LlmService 不是 getIt 单例，由 ChatStreamMixin 内部创建，且 apiKey 运行时可能变更。如果 MemoryService 直接持有 LlmService，apiKey 变更后会调用失败。

**方案**：MemoryService 通过回调获取 LLM 能力：

```dart
class MemoryService {
  final MemoryDao _dao;
  final Future<String> Function(List<Map<String, String>> messages) _llmCall;

  MemoryService({required MemoryDao memoryDao, required llmCall})
      : _dao = memoryDao, _llmCall = llmCall;

  Future<void> generateMemory(...) async {
    final result = await _llmCall(messages); // 通过回调调用，始终拿到当前有效的 LlmService
  }
}
```

ChatRepository 提供回调实现：

```dart
// lib/data/repositories/chat_repository.dart
Future<String> callLlmSync(List<Map<String, String>> messages) async {
  return _llmService.chatSync(messages: messages, model: defaultModel, temperature: 0.3);
}
```

ChatRepository / ChatStreamMixin 注入 MemoryService（P2 阶段追加构造函数参数，见 P0 Step 4）。

---

## 测试

- MemoryDao CRUD 测试
- MemoryService 搜索测试
- 记忆生成 Prompt 测试
- search_memory tool 集成测试
- add_to_favorites tool 集成测试

---

## 验证

```bash
dart format . && flutter analyze && flutter test
dart run drift_dev schema generate
dart run build_runner build --delete-conflicting-outputs
```
