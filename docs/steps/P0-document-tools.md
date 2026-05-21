# P0：文档写操作工具 + 版本快照 + diff

> 依赖：无 | 前置：现有 read_document + web_search tool calling
> 数据库迁移：v5 → v6 | 预估新增文件：5 | 预估修改文件：8

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 3 章（创作模式），理解完整设计意图
- **步骤必须按序执行**：Step 1→2→3→4→5→6→7→8，每步完成后运行 `dart format . && flutter analyze` 验证
- **Step 6-7-8 可并行**：UI 相关步骤互相不依赖
- **关键现有代码**：
  - `lib/data/repositories/chat_repository/chat_stream.dart` — 当前只有 `read_document` + `web_search` 两个 tool
  - `lib/database/database.dart` — 当前 schemaVersion = 5
  - `lib/database/tables.dart` — 当前 4 张表：Projects, Chats, Messages, FilterRules
  - `lib/utils/document_path_resolver.dart` — 已有路径解析，直接复用
  - `lib/domain/models/message.dart` — ChatMessage 当前字段：id, chatId, role, content, timestamp, audioPath, reasoningContent

---

## 目标

在创作模式下，AI 能通过 tool calling 创建和修改文档，修改前自动保存版本快照，用户可查看 diff 和撤回。

---

## 步骤清单

### Step 1：DocumentService 实现

**文件**：`lib/services/document_service.dart`（新建）

**职责**：
- createDocument(projectId, filename, content) → 创建文档文件
- updateDocument(projectId, filename, content) → 保存快照 + 覆盖写入
- readDocument(projectId, filename) → 读取文档内容
- listDocuments(projectId) → 列出文档目录下所有 .md 文件
- deleteDocument(projectId, filename) → 删除文档
- getSnapshot(projectId, filename, timestamp) → 读取版本快照
- listSnapshots(projectId, filename) → 列出所有快照

**关键逻辑**（updateDocument）：
```
1. 读取当前文件内容（旧内容）
2. 保存快照到 .versions/{filename}_{timestamp}.md
3. 计算行级 diff（旧 vs 新）
4. 写入新内容
5. 返回 DiffResult（+N, -M, 摘要）
```

**依赖**：现有 `DocumentPathResolver`（复用路径解析）

### Step 2：DiffService 实现

**文件**：`lib/services/diff_service.dart`（新建）

**职责**：
- computeDiff(oldText, newText) → List\<DiffLine\>
- summarizeDiff(diffLines) → String（如"添加了第三章，修改了第二章结尾"）
- formatDiffForDisplay(diffLines) → 富文本（红删绿增）

**算法**：简单 LCS 或 Myers diff，纯 Dart 实现。

### Step 3：新增 Tool 定义

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`（修改）

**新增工具**：

```json
create_document(filename, content)
update_document(filename, content)
list_documents()
summarize_to_document(filename, content)
```

**summarize_to_document**：LLM 将对话整理为文档的上层封装。LLM 自行读取对话历史 → 生成结构化内容 → 调此 tool 写入。内部调用 DocumentService.createDocument()。

```json
{
  "name": "summarize_to_document",
  "description": "将当前对话整理为文档保存。当用户说'整理一下'、'总结成文档'时调用。",
  "parameters": {
    "type": "object",
    "properties": {
      "filename": { "type": "string", "description": "文档文件名" },
      "content": { "type": "string", "description": "整理后的文档内容，结构清晰，去除口语化" }
    },
    "required": ["filename", "content"]
  }
}
```

**修改 `_getEnabledTools()`**：
- 所有项目（非默认）都启用文档读写工具
- 创作场景预设下始终启用

**修改 `_executeToolCall()`**：
- 新增 create_document / update_document / list_documents / summarize_to_document 分支
- 调用 DocumentService 对应方法
- update_document 执行后返回 diff 摘要，供 AI 播报
- summarize_to_document 内部调用 createDocument，TTS 播报"已整理为文档：{filename}"

### Step 4：DI 注册

**文件**：`lib/injection.dart`（修改）

```dart
// 注册 DocumentService
getIt.registerSingleton<DocumentService>(DocumentService(
  pathResolver: getIt<DocumentPathResolver>(),
));

// 注册 DiffService
getIt.registerSingleton<DiffService>(DiffService());
```

**文件**：`lib/data/repositories/chat_repository.dart`（修改）

- ChatRepository 构造函数接收 DocumentService
- 传递给 ChatStreamMixin

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`（修改）

ChatStreamMixin 构造函数扩展（增量修改，每个 P 阶段逐步添加）：

```dart
// P0 阶段：添加 DocumentService
class ChatStreamMixin {
  String _apiKey = '';
  LlmService? _llmService;
  final SearchService _searchService;
  final DocumentService _documentService;  // P0 新增
  final DiffService _diffService;          // P0 新增

  ChatStreamMixin({
    String apiKey = '',
    required SearchService searchService,
    required DocumentService documentService,  // P0 新增
    required DiffService diffService,          // P0 新增
  }) : _apiKey = apiKey,
       _searchService = searchService,
       _documentService = documentService,
       _diffService = diffService {
    // ...
  }
}
```

后续阶段追加：
- P2：`MemoryService _memoryService`
- P5：`AsyncToolCallback? onAsyncToolCall`

### Step 5：ProjectProvider 刷新回调

**问题**：AI 写文档后 ProjectProvider.documents 不会自动更新。

**解决方案**：
- DocumentService 写文档后，通过回调通知 ProjectProvider
- 回调方式：DocumentService 持有 ProjectRepository 引用，写完后调用 `projectRepo.addDocument()`
- 或：ChatStreamMixin 在 _executeToolCall 后显式调用 `projectProvider.refresh()`

**文件**：
- `lib/services/document_service.dart`（添加回调）
- `lib/data/repositories/chat_repository/chat_stream.dart`（tool 执行后刷新）

### Step 6：文档变更标记（ChatBubble）

**文件**：
- `lib/domain/models/message.dart`（修改）— ChatMessage 增加 documentChanges 字段
- `lib/widgets/chat_bubble.dart`（修改）— 显示 `📄 文档名 [+N -M]` 变更标记
- 点击变更标记 → 展开显示 diff

**数据结构**：
```dart
class DocumentChange {
  final String filename;
  final int added;   // +行数
  final int removed; // -行数
  final String diffSummary;
}
```

### Step 7：文档面板（Drawer）

**文件**：
- `lib/widgets/document_drawer.dart`（新建）— 文档列表面板
- `lib/screens/chat_screen.dart`（修改）— 添加文档面板入口按钮

**功能**：
- 列出当前项目所有文档 + 变更标记
- 点击文档 → 查看内容（全屏编辑器）
- 点击变更标记 → 显示 diff
- 长按文档 → 展开版本历史
- 版本历史中任意两版对比
- **空文档引导提示**：项目无文档时显示"和 AI 聊天时会自动创建和修改文档，试试说：帮我创建一个角色设定文档"，有文档后隐藏
- **移除**"创建文档"按钮（通过聊天创建即可）
- **保留**"上传文件"按钮（用户可能有现成文档要导入）

**同时修改项目详情页**：
- `lib/screens/project_detail_screen.dart`（修改）— 移除文档创建按钮，添加空文档引导提示
- `lib/widgets/project/document_list_section.dart`（修改）— 同上

### Step 8：焦点文档机制

**文件**：
- `lib/providers/chat_provider.dart`（修改）— 添加 focusDocument 字段
- `lib/screens/chat/chat_app_bar.dart`（修改）— 有焦点文档时显示文档按钮

**逻辑**：
- focusDocument 为 null 时，AI 操作文档需指定 filename
- focusDocument 非null 时，AI 默认操作焦点文档
- 用户通过文档面板或语音指令"打开{文档名}"切换焦点

**focusDocument 传递给 tool 执行层**：

tool 执行在 ChatStreamMixin._executeToolCall()，它无法直接访问 ChatProvider。两种方案：

**方案 A（推荐）**：焦点文档信息注入 system prompt，让 LLM 自己填充 filename。

```dart
// buildContextMessages 中
if (focusDocument != null) {
  messages.add({'role': 'system', 'content': '当前焦点文档：$focusDocument。用户说"修改文档"时默认指此文档。'});
}
```

优点：无需改 ChatStreamMixin，LLM 自然理解上下文。缺点：偶尔 LLM 可能忽略。

**方案 B**：通过 ChatRepository 传递 focusDocument 到 ChatStreamMixin。

```dart
// ChatStreamMixin 新增
String? focusDocument;

// _executeToolCall 中
if (tc.name == 'update_document') {
  final filename = tc.arguments['filename'] ?? focusDocument;
  // ...
}
```

V1 使用方案 A（简单，不改 tool 执行层），后续如有需要切换到方案 B。

---

## 数据库变更

### 新增表：document_metas

```dart
@DataClassName('DocumentMetaRow')
class DocumentMetas extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().named('project_id')();
  TextColumn get filename => text()();
  TextColumn get summary => text().nullable()();
  DateTimeColumn get lastModified => dateTime().named('last_modified')();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  Set<Column> get primaryKey => {id};
}
```

**DAO 文件**：`lib/database/daos/document_meta_dao.dart`（新建）

**迁移**：database.dart schema version +1，添加 DocumentMetas 表。

---

## 测试

- DocumentService 单元测试：创建/更新/快照/diff
- DiffService 单元测试：各种 diff 场景
- Tool calling 集成测试：create_document / update_document
- 文档面板 Widget 测试

---

## 验证

```bash
dart format . && flutter analyze && flutter test
dart run drift_dev schema generate
dart run build_runner build --delete-conflicting-outputs
```
