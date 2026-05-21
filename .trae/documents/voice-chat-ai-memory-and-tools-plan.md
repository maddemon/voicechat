# VoiceChat AI 长期记忆 & 场景化工具系统 - 实施计划

## 一、背景与目标

当前 VoiceChat 已具备完整的语音对话链路（VAD→ASR→LLM→TTS），支持基础的工具调用（read_document、web_search），但缺少以下核心能力：

| 缺失能力 | 对应场景 | 优先级 |
|---------|---------|--------|
| 长期记忆 / 跨会话回忆 | 场景1/2/3 共性 | P0 |
| AI 写文件（创建/修改文档） | 场景1 创作 | P0 |
| 学习/苏格拉底式对话模式 | 场景3 学习 | P1 |
| 场景模板（预设 prompt + 工具集） | 场景1/2/3 共性 | P1 |

---

## 二、架构总览

```
┌─────────────────────────────────────────────────────┐
│  VoiceChatOrchestrator（现有，扩展场景感知）          │
│    ├── 绑定 Project（含场景类型 & 工具配置）           │
│    ├── 注入 MemoryService                            │
│    └── 注入 DocumentService（写文件能力）              │
├─────────────────────────────────────────────────────┤
│  ChatStreamMixin（现有，扩展 tool 系统）              │
│    ├── search_memory tool ← MemoryService            │
│    ├── create_document tool ← DocumentService        │
│    ├── update_document tool ← DocumentService        │
│    ├── list_documents tool ← DocumentService         │
│    └── 现有: read_document / web_search              │
├─────────────────────────────────────────────────────┤
│  数据层（新表 + 现有表）                               │
│    ├── memories 表（新增）                            │
│    ├── projects 表（扩展: scene_type 字段）           │
│    ├── chats / messages（现有）                      │
│    └── MemoryDao / DocumentDao（新增）               │
└─────────────────────────────────────────────────────┘
```

严格的 MVVM 分层不变：

```
Views → Providers → Repositories → Services / DAOs
```

---

## 三、分阶段实施

### 阶段 A：记忆系统（P0，基础底座）

#### A1. 数据库：新增 `memories` 表

```dart
// lib/database/tables.dart 追加

class Memories extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().named('project_id').nullable()();
  TextColumn get content => text()();           // 记忆正文
  TextColumn get source => text()();            // 来源: "chat_summary" | "user_note" | "document"
  TextColumn get sourceId => text().named('source_id').nullable()(); // 关联的 chat_id
  TextColumn get keywords => text().nullable()(); // 关键词（逗号分隔）
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();

  @override
  Set<Column> get primaryKey => {id};
}
```

说明：不使用 SQLite FTS5（避免引入额外 drift 复杂度），搜索时用 `LIKE` + 关键词匹配。移动端数据量有限（预估千条级），简单文本搜索完全够用。

#### A2. DAO：`MemoryDao`

```dart
// lib/database/daos/memory_dao.dart
class MemoryDao {
  // create(Memory) → 插入记忆
  // getByProjectId(projectId) → 获取项目下所有记忆
  // search(projectId, query) → LIKE 搜索（content + keywords 字段）
  // searchGlobal(query) → 全局搜索（跨项目）
  // getRecent(projectId, limit) → 最近记忆
  // deleteBySource(projectId, chatId) → 按来源删除
  // deleteById(id)
}
```

#### A3. Domain Model：`Memory`

```dart
// lib/domain/models/memory.dart
class Memory {
  final String id;
  final String? projectId;
  final String content;
  final String source;      // chat_summary / user_note / document
  final String? sourceId;
  final String keywords;   // 逗号分隔
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

#### A4. Service：`MemoryService`

```dart
// lib/services/memory_service.dart
class MemoryService {
  final MemoryDao _dao;

  // generateMemory(chatId, chatSummary, projectId) 
  //   → 调用 LLM 从摘要中提取核心记忆点
  //     Prompt: "从以下对话摘要中提取值得长期记住的关键信息，
  //             每条信息以一行列出，并附上关键词（用逗号分隔）"
  //   → 返回 List<{content, keywords}>

  // storeMemories(projectId, memories, source, sourceId)
  //   → 批量写入 memories 表

  // search(projectId, query)
  //   → 调用 _dao.search()

  // forgetBySource(projectId, chatId)
  //   → 删除某次对话产生的记忆
}
```

#### A5. Tool：`search_memory`

```dart
// 在 chat_stream.dart 的 _getEnabledTools 中追加
{
  'type': 'function',
  'function': {
    'name': 'search_memory',
    'description': '搜索长期记忆。当用户提到"之前聊过"、"上次说过"、
                    "回顾一下"等需要回忆过去对话内容时调用。
                    也用于查找特定主题的历史讨论。',
    'parameters': {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': '搜索关键词，尽量使用用户原话中的关键词',
        },
      },
      'required': ['query'],
    },
  },
}
```

#### A6. 记忆生成时机

在 `_onLlmStreamComplete()` 之后自动触发：

```dart
// 伪代码：LLM 回复完成后
Future<void> _autoGenerateMemory(String chatId, String projectId) async {
  final summary = await _repository.getChatSummary(chatId);
  if (summary.isEmpty) return;
  
  final newMemories = await _memoryService.generateMemory(
    chatId, summary, projectId,
  );
  await _memoryService.storeMemories(
    projectId, newMemories, 'chat_summary', chatId,
  );
}
```

可选策略：
- **每个 N 轮对话后自动生成**（如每 5 轮）
- **对话结束时生成**（新话题或退出对话模式时）
- **手动触发**（语音指令："帮我记住这个"）

推荐实现：每当 `updateChatSummary()` 被调用后，用增量记忆策略（合并已有 + 新内容 → 更新记忆）。

---

### 阶段 B：文档写工具（P0，场景1 核心）

#### B1. Domain：`DocumentService`

> **已有** `DocumentPathResolver` 负责文件路径管理（复用）。

新建 `DocumentService`：

```dart
// lib/services/document_service.dart
class DocumentService {
  final DocumentPathResolver _pathResolver;

  // createDocument(projectId, filename, content) → String (relativePath)
  // readDocument(projectId, filename) → String (content)
  // updateDocument(projectId, filename, content) → void
  // deleteDocument(projectId, filename) → void
  // listDocuments(projectId) → List<String> (filenames)
  
  // getFullContent(projectId) → Map<String, String>
  //   → 读取所有文档内容（用于注入 LLM context）
}
```

#### B2. 新增 Tools

```dart
// create_document
{
  'name': 'create_document',
  'description': '创建新文档。适用于用户口述大纲、章节、设定等内容时，
                  将其保存为文档文件。',
  'parameters': {
    'filename': { 'type': 'string', 'description': '文件名，如"人物设定.txt"' },
    'content': { 'type': 'string', 'description': '文档完整内容' },
  },
  'required': ['filename', 'content'],
}

// update_document
{
  'name': 'update_document',
  'description': '修改已有文档的内容。适用于用户要求修改大纲、调整设定等场景。',
  'parameters': {
    'filename': { 'type': 'string' },
    'content': { 'type': 'string', 'description': '更新后的完整内容' },
  },
  'required': ['filename', 'content'],
}

// list_project_documents
{
  'name': 'list_project_documents',
  'description': '列出当前项目下所有文档的文件名。',
  'parameters': {},
}
```

#### B3. 工具注册与执行

在 `ChatStreamMixin._getEnabledTools()` 中：
- 所有写工具**仅在 project 非空且非默认时启用**
- 执行层 `_executeToolCall()` 中新增对应分支

#### B4. ProjectProvider 同步

`create_document` / `update_document` 执行后需通知 `ProjectProvider` 刷新 `documents` 列表：

```dart
// DocumentService 需要回调或通过 Repository 层通知
// 最简单的方案：tool 执行后直接调用 projectRepo.addDocument()
```

---

### 阶段 C：场景模板系统（P1，统一三种模式）

#### C1. Project 扩展：`sceneType`

```dart
// lib/database/tables.dart - Projects 表追加
enum SceneType {
  creative,   // 创作模式：产出文档、协同修改
  casual,     // 探索模式：快速问答、无需产出
  learning,   // 学习模式：苏格拉底式反问、知识补全
}

// Projects 表新增字段
TextColumn get sceneType => textEnum<SceneType>().named('scene_type')();
```

#### C2. 场景预设（Template）

```dart
// lib/config/scene_templates.dart
class SceneTemplate {
  final SceneType type;
  final String label;          // UI 显示
  final String defaultPrompt;  // 默认系统提示词
  final List<String> enabledTools; // 默认启用的工具
}

const sceneTemplates = {
  SceneType.creative: SceneTemplate(
    type: SceneType.creative,
    label: '创作模式',
    defaultPrompt: '你是一个写作伙伴。用户正在创作小说/文章。'
        '你需要：\n'
        '1. 与用户讨论大纲、人设、情节\n'
        '2. 主动使用 create_document 保存用户口述的内容\n'
        '3. 使用 update_document 修改文档\n'
        '4. 在每次修改后告知用户改了什么\n'
        '5. 可以提出建设性的创作建议',
    enabledTools: ['read_document', 'create_document', 'update_document', 'list_project_documents', 'search_memory', 'web_search'],
  ),
  SceneType.casual: SceneTemplate(
    type: SceneType.casual,
    label: '探索模式',
    defaultPrompt: '你是一个知识渊博的助手。'
        '简洁回答用户的问题，如果涉及实时信息请使用 web_search。'
        '回答控制在 2-3 句话内，不需要长篇大论。',
    enabledTools: ['web_search', 'search_memory'],
  ),
  SceneType.learning: SceneTemplate(
    type: SceneType.learning,
    label: '学习模式',
    defaultPrompt: '你是一个苏格拉底式的导师。你的教学方式是：\n'
        '1. 不要直接给出答案，先反问用户引导思考\n'
        '2. 发现用户的认知偏差时，温和地指正并解释\n'
        '3. 在关键决策点给出 2-3 个选项让用户选择\n'
        '4. 定期回顾：每讨论 3-4 个知识点后，总结并确认用户是否理解\n'
        '5. 记住用户的错误理解，在后续对话中适时回访\n'
        '6. 使用 search_memory 工具查找用户之前的学习记录',
    enabledTools: ['web_search', 'search_memory'],
  ),
};
```

#### C3. 创建项目时选择场景

- UI: `CreateProjectDialog` 中新增场景选择（下拉或卡片）
- 选中后自动填充对应的 `systemPrompt`、默认工具集
- 存储在 `projects.scene_type` 字段

#### C4. 运行时场景感知

`ChatStreamMixin._getEnabledTools()` 改为场景感知：

```dart
List<Map<String, dynamic>> _getEnabledTools(Project project) {
  final tools = <Map<String, dynamic>>[];
  final scene = sceneTemplates[project.sceneType];
  
  for (final toolName in scene.enabledTools) {
    switch (toolName) {
      case 'read_document': tools.addAll(documentReadTools);
      case 'create_document': tools.addAll(documentCreateTool);
      case 'update_document': tools.addAll(documentUpdateTool);
      case 'list_project_documents': tools.addAll(documentListTool);
      case 'web_search': if (_searchService.hasApiKey) tools.addAll(webSearchTool);
      case 'search_memory': tools.addAll(memorySearchTool);
    }
  }
  return tools;
}
```

---

### 阶段 D：记忆感知聊天上下文（P1，让 AI 用上记忆）

#### D1. 每次对话前注入相关记忆

在 `buildContextMessages()` 中增加 memory 注入：

```dart
// message.dart - buildContextMessages 追加参数
List<Map<String, String>> buildContextMessages({
  // ... 现有参数
  String? memoryContext,  // 新增
}) {
  // 在 system messages 之后，history 之前插入
  if (memoryContext != null && memoryContext.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【相关记忆】$memoryContext'});
  }
  // ... rest
}
```

#### D2. 记忆检索策略

两种策略，分阶段实现：

**策略 1：关键词触发（简单，先实现）**

```dart
// 在 _processWithLlm 中，发送 LLM 请求前
final memoryContext = await _buildMemoryContext(userText, projectId);
```

`_buildMemoryContext` 逻辑：
1. 用用户的当前消息作为搜索关键词
2. 调用 `MemoryDao.search(projectId, query)` 取前 5 条
3. 拼接为上下文文本

**策略 2：主动注入（后续优化）**

每次对话开始时，自动注入项目最近的 N 条记忆作为上下文。用户每次说话时不需要再搜索。

推荐先实现策略 1（简单可靠），后续可选优化为策略 2。

#### D3. 用户说"回顾一下我们之前聊的"时的流程

1. ASR 识别 → 文本："回顾一下我们之前聊的大纲"
2. `NonsenseFilter` → 通过
3. 发送给 LLM，LLM 看到系统消息中有 `search_memory` 工具定义
4. LLM 调用 `search_memory(query="大纲")`
5. 工具返回相关记忆
6. LLM 基于记忆组织回复
7. TTS 播报

---

## 四、实施步骤总结

| 步骤 | 内容 | 预估改动 | 依赖 |
|------|------|---------|------|
| **1** | 新增 `memories` 表 + `MemoryDao` | `tables.dart` + 新文件 | - |
| **2** | 实现 `MemoryService` | 新文件 `memory_service.dart` | 步骤 1 |
| **3** | 注册 `search_memory` tool | `chat_stream.dart` | 步骤 2 |
| **4** | 自动记忆生成（对话后） | `voice_chat_orchestrator.dart` | 步骤 2 |
| **5** | 实现 `DocumentService`（增删改查） | 新文件 | 复用 `DocumentPathResolver` |
| **6** | 新增写文档 tools | `chat_stream.dart` | 步骤 5 |
| **7** | Projects 表 + `scene_type` 字段 | `tables.dart` | - |
| **8** | 场景模板 + 创建项目 UI | `scene_templates.dart` + UI 修改 | 步骤 7 |
| **9** | 工具启用逻辑改为场景感知 | `chat_stream.dart` | 步骤 8 |
| **10** | 记忆感知上下文（对话前注入） | `message.dart` + `voice_chat_orchestrator.dart` | 步骤 2 |

---

## 五、数据库迁移

由于 Drift 的迁移比较复杂，建议：

1. **开发阶段**：直接删除数据库重建（`flutter clean && flutter pub get` 后重新运行）
2. **已有用户数据**：后续加入 migration 逻辑

新增 `memories` 表和 `scene_type` 列后，需重新运行：
```bash
dart run drift_dev schema generate
dart run build_runner build --delete-conflicting-outputs
```

---

## 六、关键设计决策

### 为什么不用向量数据库？

- 移动端运行 embedding 模型太重（100MB+ 模型文件）
- 调用 API 生成 embedding 增加延迟和成本
- 预期数据量千条级，SQLite LIKE 搜索 + 关键词匹配完全够用
- 后续如果需要更好的语义搜索，可以接入 DeepSeek 的 embedding API（按需扩展）

### 为什么写文档工具要"全量覆盖"而不是"增量 diff"？

- LLM 最擅长生成完整内容，做 diff 反而容易出错
- 文档通常不大（大纲几千字），全量覆盖性能无问题
- 实现简单，出错可回滚

### 为什么场景是 Project 级别的而非 Chat 级别的？

- Project 是长期的、有明确主题的容器（如"我的小说"、"学日语"）
- Chat 是一次对话会话，适合承载短期上下文
- 记忆、文档都是 Project 维度的，场景自然也应该是 Project 维度
- 用户可以随时在 Project 下创建新的 Chat，AI 通过 `search_memory` 获取之前 Chat 的记忆来延续上下文

---

## 七、风险与注意事项

1. **记忆膨胀**：对话多了后记忆可能过多，需要限制每次注入的记忆条数（建议 5 条）
2. **记忆质量**：LLM 提取的记忆可能不准确，初期可以给用户提供"查看/删除记忆"的 UI
3. **写文档冲突**：如果用户同时在 UI 编辑文档，AI 又通过 tool 修改，可能出现覆盖。建议：AI 写文档时先告知用户"我要修改 XX 文档了"
4. **API 成本**：每次自动生成记忆额外调用一次 LLM（非流式），需要控制频率