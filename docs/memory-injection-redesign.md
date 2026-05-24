# 记忆注入方案重新设计（v2）

## 问题回顾

当前 `chat_stream.dart` 中注释掉了 `memoryContext` 和 `otherChatSummaries`：

```dart
// TODO: memoryContext 和 otherChatSummaries 每次请求内容不同，
// 导致 system prompt 前缀变化，DeepSeek 前缀缓存无法命中。
```

**根因**：动态内容插入在 System Prompt 末尾、历史对话之前 → 前缀断裂 → 缓存 0%。

**但用户指出的深层问题**：
1. 创作场景新建对话时，必须看到上一个对话刚更新的摘要（"上一个 chat 聊的是第一章，那这章要从第二章开始"）
2. 上传设定文档后，LLM 应**主动读取全文**再回复（不是注入摘要就完事）
3. 模板提示词需要可演进——C/S 模式下服务端下发，不硬编码
4. 跨 chat 记忆是刚需，甚至可能需要读某个 chat 的全文

---

## 核心架构调整

### 1. 记忆快照：版本化缓存，关键事件触发刷新

**不再**是「进入 Project 时构建一次、永远不变」，而是**带版本号的缓存**。

```
快照版本 = hash(projectId + 最近修改的Chat摘要ID + 最近修改的文档ID)
```

**刷新时机**（任一触发即重建快照，产生一次 cache miss，后续恢复高命中）：
- 当前 Chat 的 `summary` 更新（一轮对话结束后异步更新）
- Project 下任一 Chat 的 `summary` 更新
- Project 下文档增/删/改
- 切换 Chat 时（如果新 Chat 的摘要已变化）
- 用户手动触发「刷新记忆」

**缓存位置**：内存 `Map<projectId, (snapshotVersion, snapshotContent)>`，不持久化快照本身（每次从 DAO 重建）。

### 2. 快照内容的三个层次

```
┌─────────────────────────────────────────────────────┐
│ Layer 1: 项目文档索引（最稳定）                        │
│   - 文件名 + 一句话摘要（来自 DocumentMetas.summary）   │
│   - 变动频率：低（仅文档增删改时）                      │
├─────────────────────────────────────────────────────┤
│ Layer 2: 近期会话摘要（中等稳定）                       │
│   - 最近 N 天、最多 M 条 Chat.summary                  │
│   - 变动频率：中（每个 Chat 结束时更新一条，新建 Chat 时列表增长）│
├─────────────────────────────────────────────────────┤
│ Layer 3: 关键记忆事实（较稳定）                         │
│   - Memories 表中 importance >= 阈值的条目             │
│   - 变动频率：低（仅 generateMemory / addFavorite 时） │
└─────────────────────────────────────────────────────┘
```

三个 Layer 合并为一个文本块，整体版本化。任意 Layer 变化 → 整体重建 → 一次 cache miss → OK。

---

## 实施步骤

### Step 1：重构 SceneTemplate 为数据驱动

将硬编码的 `scene_templates.dart` 重构为可序列化的数据模型，为 C/S 模式做准备。

**涉及文件**：
- `lib/domain/models/scene_template.dart` — 增强模板模型
- `lib/config/scene_templates.dart` — 改为从 JSON/Map 构建，保留本地默认值作为 fallback
- `lib/config/scene_template_defaults.dart` — 默认模板数据（新建）

**SceneTemplate 增加字段**：

```dart
class SceneTemplate {
  final SceneType type;
  final String label;
  final String description;
  final String defaultPrompt;           // ← 核心：可服务端下发的 prompt
  final Set<String> enabledTools;
  final MemoryConfig memoryConfig;      // ← 新增：记忆配置
  final ToolGuidance toolGuidance;      // ← 新增：工具使用引导
  final OutputFormat outputFormat;
  final List<PromptField> promptFields;
  final bool proactiveQuestioning;
  final bool requiresConfirmation;
  final String icon;
}

class MemoryConfig {
  final bool injectContext;            // 是否主动注入记忆快照
  final int recentChatDays;           // 纳入多少天内的会话摘要
  final int recentChatLimit;          // 最多纳入几条会话摘要
  final bool includeDocumentIndex;    // 是否注入文档索引
  final double minMemoryImportance;   // Memories 最低重要性阈值
  final int maxMemoryItems;           // 最多纳入几条关键记忆
}

class ToolGuidance {
  /// 引导 LLM 何时使用 read_document
  final String documentReadingHint;

  /// 引导 LLM 何时使用 search_memory
  final String memorySearchHint;

  /// 引导 LLM 何时使用 create_document / update_document
  final String documentCreationHint;
}
```

**默认模板的 MemoryConfig**：

| 场景 | injectContext | recentChatDays | recentChatLimit | includeDocIndex | minImportance |
|------|--------------|----------------|-----------------|-----------------|---------------|
| creative | true | 30 | 10 | true | 0.3 |
| learning | true | 14 | 5 | false | 0.4 |
| coding | true | 14 | 5 | false | 0.4 |
| casual | false | - | - | - | - |
| translation | false | - | - | - | - |
| roleplay | false | - | - | - | - |

> 注意：`injectContext=false` 表示不主动注入快照，完全依赖 `search_memory` tool。这不是说不需要记忆，而是记忆通路不同。

**ToolGuidance 示例（创作场景）**：

```dart
const creativeToolGuidance = ToolGuidance(
  documentReadingHint:
    '当用户上传文档、提及某个文档名称、或要求你查看/评价文档内容时，'
    '你必须先使用 read_document 工具读取文档全文，再基于内容回复用户。'
    '不要仅凭文档摘要或文件名就给出评价。',
  memorySearchHint:
    '当用户提到之前讨论过的内容但你记不清细节时，'
    '使用 search_memory 工具查找相关记忆。'
    '当跨章节创作时，主动使用 search_memory 回顾之前的设定。',
  documentCreationHint:
    '当创作内容足够完整时，主动使用 create_document 或 update_document 工具保存。'
    '每次完成一个完整章节后，提醒用户是否需要保存为文档。',
);
```

**验证**：SceneTemplate 可完全从 JSON Map 构建，`scene_templates.dart` 中的默认值作为本地 fallback。

---

### Step 2：实现版本化记忆快照管理

**新建文件**：`lib/data/repositories/chat_repository/project_memory_snapshot.dart`

```dart
class ProjectMemorySnapshot {
  final String version;          // 版本 hash
  final String content;          // 快照文本内容
  final DateTime builtAt;
}

class ProjectMemoryManager {
  final ChatDao _chatDao;
  final MemoryDao _memoryDao;
  final DocumentService _documentService;

  // 内存缓存：projectId → snapshot
  final Map<String, ProjectMemorySnapshot> _cache = {};

  /// 获取快照，版本不变则直接返回缓存
  Future<ProjectMemorySnapshot> getSnapshot(
    String projectId,
    MemoryConfig config,
  ) async {
    final currentVersion = await _computeVersion(projectId);
    final cached = _cache[projectId];

    if (cached != null && cached.version == currentVersion) {
      return cached;  // 缓存命中，零开销
    }

    // 版本变化，重建快照
    final content = await _buildSnapshotContent(projectId, config);
    final snapshot = ProjectMemorySnapshot(
      version: currentVersion,
      content: content,
      builtAt: DateTime.now(),
    );
    _cache[projectId] = snapshot;
    return snapshot;
  }

  /// 主动失效某个 Project 的缓存
  void invalidate(String projectId) {
    _cache.remove(projectId);
  }

  /// 计算版本 hash = hash(docIds + chatIds + summaryContent)
  Future<String> _computeVersion(String projectId) async {
    // 从 DAO 获取最新的文档元数据版本、Chat 摘要版本
    // 组合后取 hash
  }
}
```

**版本计算的输入**：
- Project 下所有 `DocumentMetas` 的 `(id, lastModified)` 组合
- Project 下所有 `Chats` 的 `(id, updatedAt, summary)` 组合
- Project 下所有 `Memories` 中 importance ≥ 阈值的 `(id, updatedAt)` 组合

任何一个变化 → 版本 hash 不同 → 重建快照。

**验证**：
- 同一 Chat 内连续 10 轮对话，快照版本不变 → 只构建一次
- 结束一轮对话后更新了 Chat summary → 下一轮快照版本变化 → 重建一次
- 新建 Chat → 版本变化 → 重建一次

---

### Step 3：修改 prompt 组装，动态内容放末尾

**涉及文件**：
- `lib/domain/models/message.dart` — `_buildContextEntries` 和 `buildApiContextMessages`

**核心改动**：将 entries 拆分为「静态前缀」和「动态后缀」，动态后缀插入到当前用户消息之前。

```
最终 prompt 结构:

  [System: 主提示词]                  ← SceneTemplate.defaultPrompt
  [System: 工具使用引导]              ← ToolGuidance 各字段拼接
  [System: 文档名列表]               ← 固定（仅在文档列表变化时变）
  [User: 历史消息1]                   ← 从后往前截断
  [Assistant: 历史回复1]
  [User: 历史消息2]
  [Assistant: 历史回复2]
  ...                                 ← 历史部分稳定，缓存友好
  [System: ========== 上下文参考 ==========]
  [System: 记忆快照全文]              ← Layer 1+2+3 合并 → 放在最后
  [User: 最新用户消息]                ← 仅尾部变化
```

**关键**：动态内容作为多条 `system` 消息插在最后一条 user 消息之前。这样前面所有内容（主提示词 + 历史对话）全部可缓存，只有最后几条 system + user 会变化。

> 注：DeepSeek 的缓存策略是**前缀匹配**，只要前面 N 条消息完全相同，前 N 条的 KV 就能命中。把动态内容放最后是标准做法。

**`_buildContextEntries` 重构**：

```dart
// 返回两部分
({List<_SystemEntry> static, List<_SystemEntry> dynamic}) _buildContextEntries(...) {
  final static = <_SystemEntry>[];
  final dynamic = <_SystemEntry>[];

  // 静态部分：主提示词、文档名、搜索能力（只要 project 不变就不变）
  static.add(_SystemEntry(systemPrompt));
  static.add(_SystemEntry(toolGuidanceHint));     // 工具使用引导
  if (documents case final d when d.isNotEmpty) {
    static.add(_SystemEntry('参考文档：${d.join(', ')}。需要详细内容时使用 read_document。'));
  }
  if (searchEnabled) {
    static.add(_SystemEntry('联网搜索可用，对不确定的内容使用 web_search。'));
  }

  // 动态部分：记忆快照、文档索引（版本变化时才变）
  if (memorySnapshot case final m when m.isNotEmpty) {
    dynamic.add(_SystemEntry('【项目上下文】\n$m'));
  }
  if (focusDocument case final f when f.isNotEmpty) {
    dynamic.add(_SystemEntry('当前焦点文档：$f'));
  }

  return (static: static, dynamic: dynamic);
}
```

**`buildApiContextMessages` 调整**：

```dart
List<oai.ChatMessage> buildApiContextMessages(...) {
  final (static: staticEntries, dynamic: dynamicEntries) = _buildContextEntries(...);
  final messages = <oai.ChatMessage>[];

  // 1. 静态前缀 → system messages（永远可缓存）
  for (final e in staticEntries) {
    messages.add(oai.ChatMessage.system(e.content));
  }

  // 2. 历史对话 → user/assistant（从后往前截断，稳定可缓存）
  for (final msg in truncatedHistory) {
    if (msg.role == MessageRole.user) {
      messages.add(oai.ChatMessage.user(msg.content));
    } else {
      messages.add(oai.ChatMessage.assistant(content: msg.content));
    }
  }

  // 3. 动态后缀 → system messages 在最后一条 user 之前
  for (final e in dynamicEntries) {
    messages.add(oai.ChatMessage.system(e.content));
  }

  // 4. 当前用户消息
  messages.add(oai.ChatMessage.user(currentUserMessage));

  return messages;
}
```

**验证**：
- 同一 Chat 连续对话，除最后 2~3 条消息外全部命中缓存
- 快照版本变化后（如新 Chat），首请求 cache miss，后续恢复高命中

---

### Step 4：恢复 chat_stream.dart 记忆注入 + 接入快照管理

**涉及文件**：
- `lib/data/repositories/chat_repository/chat_stream.dart`
- `lib/data/repositories/chat_repository/conversation_context_builder.dart`
- `lib/data/repositories/chat_repository.dart`
- `lib/providers/chat_provider/chat_streaming_mixin.dart`

**改动链路**：

1. `ChatStreamMixin` 持有 `ProjectMemoryManager` 实例
2. `chatStreamWithTools()` 中：
   - 根据 `project.sceneType` 获取对应 `MemoryConfig`
   - 若 `memoryConfig.injectContext == true`：调用 `memoryManager.getSnapshot(projectId, config)` 获取快照
   - 若 `false`：跳过快照，memoryContext 为空字符串
3. 删除原来的 `// TODO` 注释和注释掉的代码
4. `ConversationContextBuilder.buildContextInjections` 不再负责检索记忆（改为由快照管理器负责）

**验证**：
- creative Project 内，LLM 能看到文档摘要 + 近期 Chat 摘要 + 关键记忆
- casual Project 内，不注入任何额外上下文
- 缓存命中率：`cachedTokens / totalPromptTokens` 保持在 70%+ （首轮可能低，后续稳定）

---

### Step 5：跨 Chat 全文读取能力

用户提到可能「需要读某个 chat 的全文」。这是 `search_memory` 以外的更深层次需求。

**方案**：新增 `read_chat` tool

工具定义：
```json
{
  "name": "read_chat",
  "description": "读取指定会话的完整对话内容。当需要回顾之前的详细讨论时使用。",
  "parameters": {
    "chat_id": "会话 ID",
    "limit": "最多读取 N 条消息，默认 30"
  }
}
```

**触发场景**：
- 用户在创作 Project 中说：「回顾一下我们之前关于主角性格的讨论」
- LLM 先调用 `search_memory` 找到相关 Chat ID，再调用 `read_chat` 读取全文

**实现要点**：
- `ToolExecutor` 中新增 `read_chat` handler
- 调用 `MessageDao.getMessages(chatId, limit)` 获取消息
- 返回格式化后的对话文本

**是否必须现在就做**：可以延后。先用摘要（Chat.summary）覆盖 90% 场景。当摘要不够用（如用户需要细节而非概括）时再加上此 tool。

---

### Step 6：System Prompt 工程 —— 工具使用引导

这是你提到的「提示词工程」的核心。不同场景的 prompt 需要精确引导 LLM 何时使用各种工具。

**当前问题**：各场景的 `defaultPrompt` 过于简单，对工具使用的引导不足。

**需要在 System Prompt 中包含的引导维度**：

| 引导维度 | 创作 (creative) | 学习 (learning) | 探索 (casual) |
|----------|----------------|-----------------|---------------|
| read_document | 用户提及文档时必须先读取 | 用户提及学习资料时读取 | 不强调 |
| search_memory | 跨章节时主动回顾 | 定期回顾学习记录 | 用户问「之前」时使用 |
| create_document | 每完成一章主动保存 | 整理笔记时保存 | 不使用 |
| web_search | 查询现实参考资料 | 查最新知识 | 默认可用 |

**实现方式**：在 `ToolGuidance` 中存储各维度的文本，`_buildContextEntries` 静态部分中拼接为一个固定 system message。

```
[System: 你是创作助手...
         当用户上传或提及文档时，必须先 read_document 读取全文再回复。
         跨章节创作时主动 search_memory 回顾之前设定。
         完成完整章节后主动 create_document 保存。]
```

**验证**：用户上传文档说「看看这个设定」，LLM 第一轮就调用 `read_document`，而不是先回复再被纠正。

---

## 数据流总结

```
用户发送消息
    │
    ▼
chatStreamWithTools()
    │
    ├─ 读取 MemoryConfig（从 SceneTemplate）
    │
    ├─ injectContext == true?
    │   ├─ Yes → memoryManager.getSnapshot(projectId, config)
    │   │         ├─ 版本未变 → 复用缓存（0 开销）
    │   │         └─ 版本变化 → 重建快照（查 DAO → 拼接文本）
    │   └─ No  → memoryContext = ""
    │
    ▼
buildApiContextMessages()
    │
    ├─ 静态前缀: [System: 主提示词 + 工具引导 + 文档名]
    ├─ 历史对话: [User/Assistant × N 条]     ← 可缓存
    ├─ 动态后缀: [System: 记忆快照]           ← 版本变化时才变
    └─ 当前消息: [User: xxx]
    │
    ▼
发送给 LLM API
    │
    ▼
响应 → tool calls → 执行 → 循环（最多 5 轮）
    │
    ▼
finalizeStreaming()
    │
    ├─ 保存 assistant 消息 → 触发 Chat.summary 更新（异步）
    └─ Chat.summary 更新 → memoryManager.invalidate(projectId)
                           → 下次请求重建快照
```

---

## 关键设计决策

1. **版本化而非「一次快照」**：快照随数据变化自动刷新，一次 cache miss 的代价远小于全程无记忆的代价。

2. **记忆通路双轨制**：
   - 主动注入（快照）→ 覆盖「每次对话都需要知道的事」→ 文档摘要 + 近期会话摘要 + 关键记忆
   - 按需检索（tool call）→ 覆盖「特定情况才需要的事」→ 具体记忆搜索 + 全文读取

3. **提示词 > 代码逻辑**：引导 LLM 何时调用工具比在代码中强行注入更灵活。通过 ToolGuidance 控制行为，而非 if-else。

4. **模板可演进**：SceneTemplate 设计为可序列化数据，本地默认值作为 fallback。C/S 模式下，服务端下发 JSON → 构建 SceneTemplate → 行为一致。

5. **渐进式**：Step 1-4 是本次必须完成的（解锁记忆能力），Step 5（read_chat tool）和 Step 6（System Prompt 优化）可根据需要调整优先级。