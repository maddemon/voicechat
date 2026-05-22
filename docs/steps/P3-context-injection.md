# P3：主动上下文注入

> 依赖：P2（记忆系统） | 前置：P0（文档写操作）+ P1（场景预设）
> 数据库迁移：无 | 预估新增文件：2 | 预估修改文件：5
> ⚠️ 上下文构建方法在 P0 重构后为 ChatStreamMixin.buildContext() → buildApiContextMessages()，非 buildContextMessages()
> ⚠️ buildApiContextMessages() 返回 List\<oai.ChatMessage\>，非 List\<Map\<String, String\>\>，构造时须用 oai.ChatMessage 类型

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 6 章（主动上下文注入），理解三层注入和 md 分层策略
- **步骤必须按序执行**：Step 0→1→2→3→4→5→6
- **关键现有代码**：
  - `lib/domain/models/message.dart` — buildApiContextMessages() 返回 List\<oai.ChatMessage\>，当前注入 system prompt + projectSummary + chatSummary + documents声明 + search声明 + 历史消息
  - `lib/data/repositories/chat_repository/chat_stream.dart` — ChatStreamMixin.buildContext() 调用 buildApiContextMessages()，chatStreamWithTools() 在调用前组装上下文
  - `lib/domain/models/settings.dart` — AppSettings.model 为 String 类型，无模型元数据
  - `lib/config/app_config.dart` — AppConfig.defaultModel = 'deepseek-v4-flash'
- **前置产出**：
  - P0：DocumentService + DocumentMetas 表（文档摘要来源）
  - P1：SceneType + enabledTools（决定注入哪些上下文）
  - P2：MemoryService + search() 方法（记忆搜索来源）
- **核心修改**：ChatStreamMixin.buildContext() 和 buildApiContextMessages() 新增 3 个可选参数 + 注入逻辑，chatStreamWithTools() 在调用 buildContext() 前组装这三个参数
- **缓存优先原则**：DeepSeek 默认开启硬盘缓存，前缀匹配命中时价格降 50 倍（0.02 vs 1 元/M token）。注入顺序必须保证**前缀稳定**，同项目的连续请求中前缀部分不变即可命中缓存。绝不能随意截断/重排前缀部分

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

// buildApiContextMessages() 新增参数（返回 List<oai.ChatMessage>）
List<oai.ChatMessage> buildApiContextMessages({
  // ... 现有参数
  String? documentIndex,
  String? memoryContext,
  String? otherChatSummaries,
}) {
  // 现有逻辑（system prompt, projectSummary, chatSummary...）

  // ⚠️ 注入顺序决定缓存命中率！前缀部分（system→文档→记忆→其他对话）
  // 在同项目连续请求中几乎不变，必须放在历史消息之前且不能随意截断

  // 新增：项目文档概览（前缀层，缓存友好）
  if (documentIndex != null && documentIndex.isNotEmpty) {
    messages.add(oai.ChatMessage.system('【项目文档】\n$documentIndex'));
  }

  // 新增：相关记忆（前缀层，缓存友好）
  if (memoryContext != null && memoryContext.isNotEmpty) {
    messages.add(oai.ChatMessage.system('【相关记忆】\n$memoryContext'));
  }

  // 新增：同项目其他对话摘要（前缀层，缓存友好）
  if (otherChatSummaries != null && otherChatSummaries.isNotEmpty) {
    messages.add(oai.ChatMessage.system('【其他对话】\n$otherChatSummaries'));
  }

  // 之后才是动态部分：焦点文档、search声明、历史消息、当前消息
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

### Step 5：模型元数据 + 上下文预算控制

#### 5a：模型元数据注册

**文件**：`lib/config/model_registry.dart`（新建）

```dart
class ModelInfo {
  final String id;            // 'deepseek-v4-flash', 'deepseek-v4-pro', ...
  final String displayName;   // 'DeepSeek V4 Flash'
  final int maxContextTokens; // 上下文窗口大小
  final int maxOutputTokens;  // 最大输出
  final bool supportsCache;   // 是否支持 KV Cache 前缀缓存
}

class ModelRegistry {
  static const Map<String, ModelInfo> models = {
    'deepseek-v4-flash': ModelInfo(
      id: 'deepseek-v4-flash',
      displayName: 'DeepSeek V4 Flash',
      maxContextTokens: 1_000_000,
      maxOutputTokens: 384_000,
      supportsCache: true,
    ),
    'deepseek-v4-pro': ModelInfo(
      id: 'deepseek-v4-pro',
      displayName: 'DeepSeek V4 Pro',
      maxContextTokens: 1_000_000,
      maxOutputTokens: 384_000,
      supportsCache: true,
    ),
    // 后续接入其他模型在此扩展，例如：
    // 'gpt-4o': ModelInfo(id: 'gpt-4o', ..., maxContextTokens: 128_000, supportsCache: false),
  };

  static ModelInfo get(String modelId) =>
    models[modelId] ?? const ModelInfo(
      id: 'unknown',
      displayName: 'Unknown',
      maxContextTokens: 32_000,  // 保守默认值
      maxOutputTokens: 4_096,
      supportsCache: false,
    );
}
```

**用途**：不同模型上下文窗口差异巨大（DeepSeek V4: 1M, GPT-4o: 128K, Claude: 200K），预算策略必须基于模型能力动态调整。后续接入新模型只需在 `ModelRegistry.models` 中新增一行。

#### 5b：弹性上下文预算

**文件**：`lib/utils/context_budget.dart`（新建）

```dart
class ContextBudget {
  final ModelInfo modelInfo;

  ContextBudget({required this.modelInfo});

  /// 注入层最多占上下文窗口的 15%，为历史消息和输出留 85%
  int get maxInjectTokens => (modelInfo.maxContextTokens * 0.15).toInt();

  /// 触发截断的阈值：注入层 + 历史消息 > 80% 上下文窗口
  int get truncationThreshold => (modelInfo.maxContextTokens * 0.80).toInt();

  /// 预算分配（在 maxInjectTokens 内按比例分配）
  int get documentIndexBudget => (maxInjectTokens * 0.4).toInt();   // 文档概览 40%
  int get memoryContextBudget => (maxInjectTokens * 0.35).toInt();  // 记忆 35%
  int get otherChatBudget => (maxInjectTokens * 0.25).toInt();      // 其他对话 25%

  /// 截断策略：
  /// 1. 仅在总上下文接近 truncationThreshold 时才触发
  /// 2. 前缀部分（文档概览、记忆）优先保留，不轻易截断（保护缓存命中率）
  /// 3. 先截断动态部分：其他对话摘要 → 历史消息（从旧到新裁剪）
  /// 4. 记忆只注入 importance > 0.5 的条目
  /// 5. 文档概览超 documentIndexBudget 时只保留最近修改的文档
  ContextInjectionResult allocate({
    required String documentIndex,
    required String memoryContext,
    required String otherChatSummaries,
    required int historyTokens,
  }) { /* ... */ }
}

class ContextInjectionResult {
  final String documentIndex;
  final String memoryContext;
  final String otherChatSummaries;
  final int maxHistoryTokens;  // 历史消息可用 token 预算
  final bool truncated;        // 是否发生了截断
}
```

**核心策略变化（vs 旧版 2000 token 硬上限）**：

| 旧设计 | 新设计 |
|--------|--------|
| 硬上限 2000 token | 弹性：上下文窗口 × 15%（DeepSeek V4 → 150K, GPT-4o → 19.2K） |
| 无条件截断 | 仅在注入 + 历史 > 80% 窗口时才触发 |
| 文档概览最低优先级 | **文档概览最高优先级**（前缀层，缓存友好，不轻易截断） |
| 不感知模型 | 基于 ModelInfo 动态调整，新模型只需注册元数据 |
| 无缓存考虑 | 前缀部分（system→文档→记忆）稳定，最大化 KV Cache 命中率 |

**缓存命中率监控**：利用 DeepSeek API 返回的 `usage.prompt_cache_hit_tokens` 和 `prompt_cache_miss_tokens`，在 `chatStreamWithTools()` 的流式响应结束时记录命中率，作为截断策略的反馈信号（命中率下降 → 前缀被破坏 → 减少截断）。

### Step 6：全局记忆注入

**文件**：`lib/data/repositories/chat_repository/chat_stream.dart`（修改）

在 chatStreamWithTools() 中构建上下文时，额外搜索全局记忆（projectId = null）并合并到 memoryContext：
- 用户偏好
- 全局收藏
- 跨主题 insight

---

## 测试

- buildContext / buildApiContextMessages 扩展参数测试
- ModelRegistry 模型查询 + 未知模型回退测试
- ContextBudget 弹性预算测试（不同模型窗口 → 不同预算）
- ContextBudget 截断策略测试（前缀优先保留、动态部分先截断）
- 文档概览生成测试
- 集成测试：完整三层注入 → 验证 LLM 收到的上下文顺序和内容
- 缓存命中率监控测试（验证 usage 字段解析）

---

## 验证

```bash
dart format . && flutter analyze && flutter test
```
