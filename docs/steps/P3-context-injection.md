# P3：主动上下文注入

> 依赖：P2（记忆系统） | 前置：P0（文档写操作）+ P1（场景预设）
> 数据库迁移：无 | 预估新增文件：1 | 预估修改文件：4
> ⚠️ 上下文构建方法在 P0 重构后为 ChatStreamMixin.buildContext() → buildApiContextMessages()，非 buildContextMessages()

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 6 章（主动上下文注入），理解三层注入和 md 分层策略
- **步骤必须按序执行**：Step 0→1→2→3→4→5→6
- **关键现有代码**：
  - `lib/domain/models/message.dart` — buildApiContextMessages() 当前注入 system prompt + projectSummary + chatSummary + documents声明 + search声明 + 历史消息
  - `lib/data/repositories/chat_repository/chat_stream.dart` — ChatStreamMixin.buildContext() 调用 buildApiContextMessages()，chatStreamWithTools() 在调用前组装上下文
- **前置产出**：
  - P0：DocumentService + DocumentMetas 表（文档摘要来源）
  - P1：SceneType + enabledTools（决定注入哪些上下文）
  - P2：MemoryService + search() 方法（记忆搜索来源）
- **核心修改**：ChatStreamMixin.buildContext() 和 buildApiContextMessages() 新增 3 个可选参数 + 注入逻辑，chatStreamWithTools() 在调用 buildContext() 前组装这三个参数

---

## 目标

每次对话前自动注入三层上下文（文档概览 + 记忆 + 其他对话摘要），让 AI 拥有项目全局理解，无需 subagent。

---

## 步骤清单

### Step 0：注入开关配置

**文件**：`lib/domain/models/settings.dart`（修改）

新增 `contextInjectionEnabled` 布尔设置（默认 true）。

**文件**：`lib/providers/settings_provider.dart`（修改）

读写 `contextInjectionEnabled`。

**用途**：A/B 测试和降级。用户感知到延迟增加或 token 消耗过高时可以关掉。关闭后仅保留现有逻辑（system prompt + 历史消息），不注入文档概览/记忆/其他对话。

### Step 1：buildContext / buildApiContextMessages 扩展

⚠️ **方法名变更**：P0 重构后，上下文构建方法为 `ChatStreamMixin.buildContext()` 和 `buildApiContextMessages()`（非 `buildContextMessages()`）。

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`（修改 buildContext）

**文件**：`lib/domain/models/message.dart`（修改 buildApiContextMessages）

新增参数：
```dart
// ChatStreamMixin.buildContext() 新增参数
Future<List<oai.ChatMessage>> buildContext({
  // ... 现有参数
  String? documentIndex,      // 项目文档概览
  String? memoryContext,      // 相关记忆
  String? otherChatSummaries, // 同项目其他对话摘要
}) async { /* ... */ }

// buildApiContextMessages() 新增参数
List<Map<String, String>> buildApiContextMessages({
  // ... 现有参数
  String? documentIndex,
  String? memoryContext,
  String? otherChatSummaries,
}) {
  // 现有逻辑...

  // 新增：项目文档概览
  if (documentIndex != null && documentIndex.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【项目文档】\n$documentIndex'});
  }

  // 新增：相关记忆
  if (memoryContext != null && memoryContext.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【相关记忆】\n$memoryContext'});
  }

  // 新增：同项目其他对话摘要
  if (otherChatSummaries != null && otherChatSummaries.isNotEmpty) {
    messages.add({'role': 'system', 'content': '【其他对话】\n$otherChatSummaries'});
  }
}
```

### Step 2：文档概览生成

**文件**：`lib/services/document_service.dart`（修改）

新增方法：
- buildDocumentIndex(projectId) → String
  - 读取 document_metas 表中所有文档摘要
  - 格式化为 `大纲.md: 主角3人，非线性叙事\n角色设定.md: 李明(内向觉醒)...`

**文档摘要生成**：
- 每次文档修改后，异步调 LLM 生成摘要（几句话）
- 存入 document_metas.summary
- 生成 Prompt："用一句话概括以下文档的核心内容：\n{content}"

### Step 3：相关记忆搜索注入

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`（修改）

在 chatStreamWithTools() 方法中，buildContext() 调用前：
```dart
final memoryContext = await _memoryService.search(
  userMessage,
  projectId: project.id,
);
```

将结果传给 buildContext() 的 memoryContext 参数。

### Step 4：其他对话摘要注入

**文件**：`lib/database/daos/chat_dao.dart`（修改）

新增方法：
- getSummariesByProject(projectId, {limit = 5}) → List\<{title, summary}\>

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`（修改）

在 chatStreamWithTools() 中构建上下文时获取同项目其他对话摘要并传给 buildContext()。

### Step 5：Token 预算控制

**文件**：`lib/utils/context_budget.dart`（新建）

```dart
class ContextBudget {
  static const int maxInjectTokens = 2000; // 不含历史消息和 system prompt

  /// 按优先级截断：其他对话 → 记忆 → 文档概览
  static String truncate({
    required String documentIndex,
    required String memoryContext,
    required String otherChatSummaries,
  }) { /* ... */ }
}
```

**策略**：
- 注入总量上限 2000 token
- 超出时按优先级截断：其他对话摘要 → 记忆 → 文档概览
- 记忆只注入 importance > 0.5 的条目
- 文档概览超过 1000 token 时只保留最近修改的文档

### Step 6：全局记忆注入

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`（修改）

在 chatStreamWithTools() 中构建上下文时，额外搜索全局记忆（projectId = null）并合并到 memoryContext：
- 用户偏好
- 全局收藏
- 跨主题 insight

---

## 测试

- buildContext / buildApiContextMessages 扩展参数测试
- Token 预算控制截断测试
- 文档概览生成测试
- 集成测试：完整三层注入 → 验证 LLM 收到的上下文

---

## 验证

```bash
dart format . && flutter analyze && flutter test
```
