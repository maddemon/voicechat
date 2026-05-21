# VoiceChat 功能设计方案

> 版本: 0.8.0 | 日期: 2026-05-21 | 状态: 设计定稿

---

## 目录

- [1. 产品定位](#1-产品定位)
- [2. 场景预设系统](#2-场景预设系统)
- [3. 创作模式：文档操作 Tool Calling](#3-创作模式文档操作-tool-calling)
- [4. 学习模式：反问机制](#4-学习模式反问机制)
- [5. 记忆系统](#5-记忆系统)
- [6. 主动上下文注入](#6-主动上下文注入)
- [7. 语音指令系统](#7-语音指令系统)
- [8. 本地小模型评估](#8-本地小模型评估)
- [9. 用户资产持久化](#9-用户资产持久化)
- [10. 现状与差距分析](#10-现状与差距分析)
- [11. 实施优先级](#11-实施优先级)
- [12. 风险与缓解](#12-风险与缓解)

---

## 1. 产品定位

**息屏语音AI助手** — 蓝牙耳机是主交互界面，手机屏幕是辅助/回顾界面。

核心场景：

| 场景 | 目的 | 产出 |
|------|------|------|
| 创作 | 写小说/写代码/做计划 | 文档/代码 |
| 探索 | 旅游/日常问答 | 无（可选收藏） |
| 学习 | 领域学习/认知纠偏 | 学习笔记（可选） |

---

## 2. 场景预设系统

### 核心理念

场景之间的差异本质是 **提示词 + 工具集 + 交互策略** 的组合。不应硬编码三种模式，而应设计为可扩展的场景预设系统，用户可选择预设，也可自定义。

### 数据模型

```dart
class ScenarioPreset {
  final String id;
  final String name;
  final String description;
  final String systemPromptTemplate;  // 核心：提示词模板
  final Set<ToolCapability> tools;    // 可用工具集
  final TtsStrategy ttsStrategy;      // TTS 策略
  final MemoryBehavior memoryBehavior; // 记忆行为
  final OutputFormat outputFormat;    // 输出格式（普通/结构化选项）
  final bool documentBinding;        // 是否绑定文档
  final bool requiresConfirmation;   // 文档修改是否需要确认
  final bool proactiveQuestioning;   // AI 是否主动反问
  final String icon;                 // 预设图标
  final List<PromptField> promptFields; // 结构化提示词字段
}

class PromptField {
  final String key;          // 如 "synopsis", "style", "goal", "level"
  final String label;        // 如 "故事梗概"、"写作风格"
  final String placeholder;  // 占位提示文本
  final bool multiline;      // 是否多行
  final bool required;       // 是否必填
}

enum ToolCapability { readDocument, writeDocument, webSearch, askQuestion }
enum TtsStrategy { full, concise, stepByStep }
enum MemoryBehavior { full, minimal, topicOnly }
enum OutputFormat { plain, structuredOptions, bilingual }
```

### 结构化提示词输入

主题的提示词不再是巨大空白输入框，而是根据场景预设显示**带占位提示的结构化字段**：

**创作模式**：
```
┌─ 故事梗概 ─────────────────────────┐
│  描述你的故事核心设定、主角、世界观...  │
│  例如：一个内向的程序员意外获得时间   │
│  回溯能力，每次回溯都会失去一段记忆   │
└──────────────────────────────────────┘
┌─ 写作风格偏好 ─────────────────────┐
│  如：简洁硬朗 / 细腻抒情 / 幽默讽刺 │
└──────────────────────────────────────┘
```

**学习模式**：
```
┌─ 学习目标 ─────────────────────────┐
│  你想学什么？如：英语四级 / Rust入门 │
└──────────────────────────────────────┘
┌─ 当前水平 ─────────────────────────┐
│  零基础 / 有一些基础 / 想深入       │
└──────────────────────────────────────┘
```

**拼接逻辑**：用户填写后，app 自动拼装为 system prompt：
```
你是创作助手。
【故事梗概】{synopsis}
【写作风格】{style}
{defaultPrompt的剩余部分}
```

**语音输入**：每个字段旁有麦克风按钮，语音输入直接填入该字段。

### 预设列表

| 预设 | 提示词核心 | 工具 | 特殊行为 |
|------|-----------|------|----------|
| 创作 | "你是创作助手，主动帮用户产出文档内容，修改前确认" | 读写文档 + 搜索 | 文档绑定、版本管理、修改确认 |
| 探索 | "你是百科助手，简洁准确回答" | 搜索 | 可收藏 |
| 学习 | "你是苏格拉底式导师，用反问引导，纠正认知偏差" | 搜索 + 出题 | 结构化选项输出、主动反问 |
| 编程 | "你是编程助手，分析代码、写代码、调试" | 读写文档 + 搜索 | 代码高亮、文件操作 |
| 翻译 | "你是翻译专家，保持原文风格" | 无 | 双语对照输出 |
| 角色扮演 | 用户自定义角色设定 | 搜索 | 长期角色记忆 |

### 关键设计

1. **用户可自定义预设**：从现有预设复制 → 修改提示词/工具 → 保存为新预设
2. **预设只是 Project 的模板**：创建新主题时选择预设，创建后提示词仍可在主题内微调
3. **工具集可组合**：文档操作、搜索、出题等作为独立能力开关，而非绑定模式
4. **交互策略可配置**：`requiresConfirmation`、`proactiveQuestioning` 等做成开关
5. **预设与 Project 关联**：Project 新增 `scenarioPresetId` 字段，记录创建时使用的预设

### 场景切换方式

- **语音指令**："切换到创作模式" / "开始学习"
- **新建主题时选择**：展示预设列表，用户点选
- **主题详情页切换**：可随时切换当前主题的预设（会重新应用提示词，不影响历史消息）

---

## 3. 创作模式：文档操作 Tool Calling

### 现状

现有 `read_document` 只能读，需要扩展完整的文档工具集。

### 焦点文档机制

两种聊天场景统一为**焦点文档**（可选）：

```dart
// ChatProvider 中
String? focusDocument; // null = 无焦点，非 null = 当前聚焦的文档文件名
```

| 状态 | AI 行为 | UI 表现 |
|------|---------|---------|
| 有焦点文档 | 读写默认操作焦点文档，也可操作其他文档 | 顶部显示文档按钮，点击查看内容 |
| 无焦点文档 | 每次操作需指定文档名，或由 AI 自行判断 | 顶部显示文档面板入口 |

不是两种模式，只是焦点状态不同，类似 IDE 中"打开了一个文件"和"没打开文件"。

### 扩展工具定义

```json
// 已有
read_document(filename) → 文档全文

// 需新增
create_document(filename, content)   → 创建新文档
update_document(filename, content)   → 全量覆盖更新文档
list_documents()                     → 列出当前主题所有文档及摘要
```

当有焦点文档时，`filename` 可省略，默认操作焦点文档。

### 设计决策：全量覆盖而非 diff

- LLM 最擅长生成完整内容，做 diff 反而易出错
- 文档通常不大（大纲几千字），全量覆盖性能无问题
- 配合**版本快照 + diff 查看**，出错可恢复可对比

### 文档修改完整流程

```
AI 调用 update_document("大纲.md", newContent)
  │
  ├─ 1. 读取当前大纲.md（旧内容）
  ├─ 2. 保存快照到 .versions/大纲_时间戳.md
  ├─ 3. 计算行级 diff（旧 vs 新）
  ├─ 4. 写入新内容到大纲.md
  └─ 5. 返回 diff 摘要给 AI → AI 语音告知用户改了什么
```

### 两级确认机制

由场景预设的 `requiresConfirmation` 开关控制：

- **小改动**（追加几行、修正措辞）：AI 直接执行，语音播报"已更新大纲第三章"
- **大改动**（覆盖整个文档）：AI 先说"我准备把角色设定替换为...，确认吗？"，用户说"确认"才执行

**V1 简化**：先不做确认机制，AI 修改文档后直接播报改了什么，用户觉得不对再"撤回"。版本快照兜底，比确认流程简单得多，避免 VoiceChatOrchestrator 状态机增加 `waitingConfirmation` 状态的复杂度。

### 文档变更在对话中的展示

助手消息中涉及文档操作的，增加**文档变更标记**：

```
┌─────────────────────────────────────────┐
│  我在大纲里添加了第三章的设定：           │
│  ...                                    │
│  📄 大纲.md  [+12 -3]  ← 可点击展开 diff│
└─────────────────────────────────────────┘
```

- 点击变更标记 → 展开显示 diff（红色删/绿色增）
- 语音环境下 → AI 播报变更摘要

### 文档面板（Drawer）

聊天顶部一个按钮，点击弹出 Drawer panel，罗列当前主题涉及的所有文档：

```
┌─ 文档面板 ──────────────────────────┐
│  📄 大纲.md         [+12 -3]  2分钟前│  ← 点击看内容，点击变更看 diff
│  📄 角色设定.md      [+5 -1]   5分钟前│
│  📄 世界观.md                     未改 │
│                                      │
│  ── 版本历史（长按展开）──            │
│  大纲.md                             │
│    ├── 当前版本        14:30          │
│    ├── v2 (修改前)     14:30  [对比]  │
│    └── v1 (修改前)     13:15  [对比]  │
└──────────────────────────────────────┘
```

- 点击文档 → 查看当前内容（最新版）
- 点击变更标记 `[+N -M]` → 从 `.versions/` 读最新快照，与当前文件对比，显示 diff
- 长按文档 → 展开版本历史，任意两版之间对比
- 空文档时显示引导提示："和 AI 聊天时会自动创建和修改文档，试试说：帮我创建一个角色设定文档"
- 保留"上传文件"按钮（导入现成文档），移除"创建文档"按钮（通过聊天创建即可）

### 查看修改差异（汇总）

| 场景 | 方式 |
|------|------|
| AI 刚改完 | 回复中自动带变更标记 `📄 文档名 [+N -M]`，可点击 |
| 用户追问"具体改了什么" | 语音指令"改了什么" → TTS 播报 diff 摘要 |
| 文档面板中 | 点击变更标记 `[+N -M]` → 屏幕显示 diff |
| 版本历史中 | 任意两版对比 → 屏幕显示 diff |

### 文档版本管理

```
projects/{id}/
  ├── 大纲.md                    ← 当前版本（AI 覆盖写入）
  ├── 角色设定.md
  └── .versions/                  ← 隐藏目录，存历史快照
      ├── 大纲_20260521_143000.md  ← AI 修改前自动保存
      ├── 大纲_20260521_152000.md
      └── 角色设定_20260521_143000.md
```

- 每次 AI 修改文档前，自动复制一份到 `.versions/` 目录（带时间戳）
- 语音指令"撤回修改" → 恢复最近一个版本
- 连续撤回 → 依次回退更早的快照
- 默认保留最近 10 个版本，可配置

**Diff 查看原理**：全量覆盖不影响 diff 可观测性，因为快照在覆盖前已保存，查看 diff 时从 `.versions/` 读快照与当前文件对比。

### Diff 计算方式

纯 Dart 实现简单行级 diff：

```dart
List<DiffLine> computeDiff(String oldText, String newText) {
  final oldLines = oldText.split('\n');
  final newLines = newText.split('\n');
  // 简单的 LCS 或 Myers diff 算法
  // 返回: [{type: added, line: 5, content: "..."}, ...]
}
```

### 文档存储位置

现有 `Project.documents` 存的是文件路径列表。建议改为：

- **主题内文档** → 公共目录 `Documents/VoiceChat/projects/{projectId}/` 下的 Markdown 文件
- 文档自动跟随 Project，删除 Project 时可选择保留文档
- `list_documents` 扫描该目录即可

---

## 4. 学习模式：反问机制

### 结构化选项输出

通过 **function calling** 实现结构化选项，比 prompt 约束 JSON 格式更可靠（便宜模型如 deepseek-v4-flash 的自由文本 JSON 输出不稳定，容易解析失败）。

**Tool 定义**：

```json
{
  "name": "ask_question",
  "description": "向用户提出选择题，用于学习模式的苏格拉底式引导。当需要用户做出选择或确认理解时调用。",
  "parameters": {
    "type": "object",
    "properties": {
      "text": {
        "type": "string",
        "description": "问题文本"
      },
      "options": {
        "type": "array",
        "items": {
          "type": "object",
          "properties": {
            "id": {"type": "string"},
            "label": {"type": "string"}
          }
        },
        "description": "选项列表"
      },
      "allow_custom": {
        "type": "boolean",
        "description": "是否允许用户自由回答（而非仅选择选项）"
      }
    },
    "required": ["text", "options"]
  }
}
```

**LLM 调用示例**：

```json
ask_question(
  text: "关于这个问题，你更倾向哪种理解？",
  options: [
    {"id": "1", "label": "A是根本原因"},
    {"id": "2", "label": "B只是表面现象"},
    {"id": "3", "label": "两者有关联"}
  ],
  allow_custom: true
)
```

### 交互流程

1. LLM 调用 `ask_question` tool → App 解析结构化参数
2. TTS 播报问题 + 逐条播报选项
3. 用户回答"2"或"我觉得是 B 只是表面现象"
4. App 识别选项 ID 或自由文本，作为 tool result 返回给 LLM
5. LLM 继续引导或给出解释

### 实现方式

- 使用 function calling 而非 prompt 约束 JSON，格式可靠性由 API 保证
- App 端拦截 `ask_question` tool call，切换到"等待选择"状态
- 用户回复时，如果是数字且在选项范围内，自动映射为选项内容

---

## 5. 记忆系统

### 架构分层

```
┌─────────────────────────────────────────────┐
│              记忆检索层                        │
│  核心上下文：md 分层注入（确定性，不漏）        │
│  模糊回忆：关键词/向量搜索（概率性，补充）       │
├─────────────────────────────────────────────┤
│           主题记忆 (Project 级)                │
│  • project.summary (已有)                    │
│  • 项目文档内容                                │
│  • 该主题下所有对话摘要                         │
│  • 用户画像片段(该主题相关)                     │
│  • 用户收藏（收藏即记忆）                       │
├─────────────────────────────────────────────┤
│           长期记忆 (全局)                      │
│  • 用户画像：偏好/专业/表达习惯                 │
│  • 知识图谱：已知概念/待学概念                   │
│  • 重要对话片段(跨主题)                         │
│  • 全局收藏（跨主题素材）                       │
└─────────────────────────────────────────────┘
```

### 数据库新增表

```dart
// 记忆条目表
@DataClassName('MemoryRow')
class Memories extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().named('project_id').nullable()(); // null = 全局
  TextColumn get type => text()(); // profile/fact/preference/summary/insight
  TextColumn get content => text()();
  TextColumn get keywords => text().nullable()(); // 关键词（逗号分隔），用于 LIKE 搜索
  TextColumn get source => text()(); // 来源: chat_summary / user_note / document
  TextColumn get sourceId => text().named('source_id').nullable()(); // 关联的 chat_id 等，支持溯源和按来源删除
  TextColumn get embeddingJson => text().named('embedding_json').nullable()(); // v2 阶段启用
  RealColumn get importance => real().withDefault(const Constant(0.5))();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get lastAccessedAt => dateTime().named('last_accessed_at')();
  Set<Column> get primaryKey => {id};
}
```

**说明**：
- `keywords` 字段：LLM 提取记忆时同时生成关键词，供 LIKE 搜索使用
- `source` + `sourceId`：支持溯源（知道记忆来自哪次对话）和按来源删除
- `embeddingJson`：预留字段，v2 阶段启用，当前为 null

### 记忆写入时机

| 时机 | 写入内容 | 类型 |
|------|----------|------|
| 每轮对话结束 | AI 自动提取关键信息 + 关键词 → Memories | fact/insight |
| 主题对话累积 > 20 轮 | 生成 chatSummary → 更新 chat.summary | summary |
| 用户表达偏好 ("我喜欢短回答") | 提取偏好 → Memories | preference |
| 学习模式对话结束 | 提取用户认知状态 → Memories | fact |
| 主题切换时 | 更新 project.summary | summary |

### 记忆生成方式

每次对话结束后，异步调用 LLM 提取记忆：

```
Prompt: "从以下对话中提取值得长期记住的关键信息。
每条信息一行，格式：内容 | 关键词1,关键词2,关键词3

对话摘要：{chatSummary}
最近对话：{recentMessages}"
```

LLM 返回示例：
```
主角时间线设定为非线性叙事 | 时间线,叙事,主角
用户偏好简短回答 | 偏好,简短
```

### 记忆检索：分阶段实现

#### 阶段 1：关键词搜索（P2，先实现）

```dart
// MemoryDao
Future<List<MemoryRow>> search(String query, {String? projectId, int limit = 5}) {
  // 在 content 和 keywords 字段中 LIKE 搜索
  // SELECT * FROM memories
  //   WHERE (project_id = ? OR project_id IS NULL)
  //     AND (content LIKE '%query%' OR keywords LIKE '%query%')
  //   ORDER BY importance DESC, last_accessed_at DESC
  //   LIMIT ?
}
```

**局限性**：用户说"时间线"搜不到"时间设定"，语义相似但字面不同。

**Tool 定义**：

```json
{
  "name": "search_memory",
  "description": "搜索长期记忆。当用户提到'之前聊过'、'上次说过'、'回顾一下'等需要回忆过去对话内容时调用。",
  "parameters": {
    "type": "object",
    "properties": {
      "query": {
        "type": "string",
        "description": "搜索关键词，尽量使用用户原话中的关键词"
      }
    },
    "required": ["query"]
  }
}
```

#### 阶段 2：向量搜索（P3，后续升级）

当关键词搜索体验无法容忍时，用户可选择配置 Embedding API。

**Embedding 独立配置，不绑定 LLM 提供商：**

```dart
class EmbeddingService {
  final String baseUrl;  // 独立地址
  final String apiKey;   // 独立 Key
  final String model;    // 如 "bge-large-zh-v1.5"

  Future<List<double>> embed(String text) async { /* ... */ }
}
```

**支持 OpenAI 兼容格式的提供商**：

| 提供商 | 接口 | embedding 模型 | 备注 |
|--------|------|---------------|------|
| DeepSeek | `/v1/embeddings` | deepseek-embedding | 有免费额度 |
| 硅基流动 SiliconFlow | `/v1/embeddings` | bge-large-zh-v1.5 | 有免费额度 |
| 智谱 AI | `/v1/embeddings` | embedding-3 | 有免费额度 |
| 阿里通义 | `/v1/embeddings` | text-embedding-v3 | 有免费额度 |
| OpenAI | `/v1/embeddings` | text-embedding-3-small | 付费 |

**降级策略**：如果用户没配 embedding → 回退到关键词搜索，功能可用但体验打折。

**设置页 UI**：

```
┌─ Embedding 配置 ─────────────────────┐
│  预设提供商: [DeepSeek ▼]            │  ← 下拉选择，自动填充
│  API 地址:   https://api.deepseek.com│  ← 可手动改
│  API Key:    sk-****                 │
│  模型:       deepseek-embedding      │  ← 可手动改
│  [测试连接]                           │
└──────────────────────────────────────┘
```

### 记忆检索流程

用户说"上次我们聊的那个关于时间线的设定"：

1. ASR 识别文字
2. LLM 调用 `search_memory(query="时间线")`
3. App 执行搜索（v1: LIKE / v2: embedding similarity）
4. 返回匹配的记忆条目给 LLM
5. LLM 基于记忆组织回复："是的，上次我们讨论了时间线设定，目前设定是..."

### 记忆注入上下文

在 `buildContextMessages()` 中，每次对话前自动注入相关记忆：

```dart
// 对话前自动搜索记忆
final memoryContext = await memoryService.search(userMessage, projectId: projectId);
if (memoryContext.isNotEmpty) {
  messages.add({'role': 'system', 'content': '【相关记忆】$memoryContext'});
}
```

### 收藏即记忆

收藏不是终点，收藏是让 AI 更懂你的起点。收藏内容自动存入记忆系统，未来对话中 AI 可自动检索和引用。

**收藏交互**：

| 操作 | 方式 |
|------|------|
| 手机上 | 消息旁按钮（播放/复制/收藏，点击收藏） |
| 语音 | LLM 通过 `add_to_favorites` tool 处理（"收藏这个"由 AI 理解上下文后调用） |

**收藏 tool 定义**（交由 LLM 调用，而非语音指令匹配）：

```json
{
  "name": "add_to_favorites",
  "description": "收藏当前讨论的要点到记忆系统。当用户说'收藏'、'记下来'、'这个不错'时调用。",
  "parameters": {
    "type": "object",
    "properties": {
      "content": {
        "type": "string",
        "description": "收藏的内容摘要"
      },
      "keywords": {
        "type": "string",
        "description": "关键词，逗号分隔"
      }
    },
    "required": ["content"]
  }
}
```

比语音指令匹配更准确——LLM 能理解"这个"指代什么，关键词匹配不能。

**收藏后发生什么**：

```
用户收藏一条消息
  │
  ├─ 1. 存入 Memories 表（type: insight, source: user_favorite）
  ├─ 2. 自动提取关键词（异步调 LLM）
  ├─ 3. 归属当前 Project（如果有的话，否则全局）
  └─ 4. 未来对话中，AI 自动搜索到这条收藏并参考
```

**收藏夹 UI**：

```
┌─ 收藏夹 ──────────────────────────┐
│  🔍 搜索收藏...                    │
│                                    │
│  📌 小说创作                       │  ← 按 Project 分组
│    • "主角的觉醒应该发生在失去之后"   │
│    • "非线性叙事的三个关键转折点"     │
│                                    │
│  📌 全局                           │
│    • "费曼学习法：教别人来验证理解"   │
│    • "好的大纲先写结局再倒推"        │
│                                    │
│  [导出为 Markdown]                  │
└────────────────────────────────────┘
```

- 按 Project 分组显示
- 支持搜索（复用记忆系统的搜索能力）
- 可导出为 Markdown（写作素材整理）
- 支持编辑/删除（用户可修正收藏内容）

**vs 简单收藏**：

| | 简单收藏 | 收藏即记忆 |
|---|---|---|
| 只能手动翻阅 | 是 | 否，AI 自动检索 |
| 跨主题可用 | 否 | 是（全局收藏） |
| 创作时可引用 | 否 | AI 自动引用相关素材 |
| 实现复杂度 | 低 | 中（复用 Memories 表） |

### md 分层策略（借鉴 CLAUDE.md）

Claude Code 摒弃 RAG，用 md 文件分层直接注入上下文，**准确度更高**：

| | RAG（向量搜索） | md 分层（直接注入） |
|---|---|---|
| 召回 | 概率性的，可能漏 | **确定性的，不漏** |
| 可控性 | 黑盒 | **用户可直接编辑，精确控制** |
| 可审计 | 无法检查 | **打开就能看到注入了什么** |
| 延迟 | 需搜索步骤 | **零延迟** |
| 依赖 | embedding + 向量库 | **无额外依赖** |
| 容量 | 适合海量数据 | 受上下文窗口限制 |

**我们的分层对应**：

```
用户级（每次注入，相当于 ~/.claude/CLAUDE.md）
  └── 用户偏好 + 全局收藏 + 全局记忆

项目级（每次注入，相当于项目 CLAUDE.md）
  ├── system prompt（项目设定）
  ├── 文档概览（各文档摘要）
  └── 其他对话摘要

对话级（当前上下文）
  ├── 最近 N 条历史消息
  └── 搜索到的相关记忆（RAG 补充）
```

**设计原则**：核心上下文用 md 分层注入（确定性），模糊回忆用搜索补充（概率性）。

**用户可编辑**：像 CLAUDE.md 一样，用户应能查看和编辑注入给 AI 的上下文：
- Project 的 system prompt → 已可编辑
- 记忆条目 → 查看/删除/编辑
- 收藏内容 → 查看/编辑标签
- 文档摘要 → 可手动修正

---

## 6. 主动上下文注入

### 问题背景

纯 Chat 模式的 AI 只关注当前消息，缺乏项目全局理解，容易：
- 不遵守已有设定风格
- 写重复内容
- 不知道用户之前讨论过什么
- 每次都需要用户手动提及背景

Solo/Quest 模式通过 subagent 主动搜索项目代码来解决，但代价高（多次 LLM 调用、高 token、慢）。

### 方案：主动注入（比 Chat 聪明，比 Solo 便宜）

**不需要 subagent**。在每次对话前，自动将三层上下文注入 system prompt，AI 开箱即拥有丰富上下文。

### 三层注入

```
用户发消息 "第三章主角的心理变化怎么写？"
  │
  ├─ 第一层：项目文档概览（自动注入）
  │     "本项目有以下文档：
  │      大纲.md: 主角3人，非线性叙事，5章结构
  │      角色设定.md: 李明(内向觉醒)、张华(外向堕落)、王芳(智者)
  │      第一章.md: 已完成，主角相遇场景"
  │
  ├─ 第二层：相关记忆（自动搜索注入）
  │     "相关记忆：用户之前讨论过主角性格弧线，设定为从内向到觉醒"
  │
  ├─ 第三层：同项目其他对话摘要（自动注入）
  │     "其他对话：
  │      第二章起稿: 讨论了主角与配角的冲突
  │      角色设定: 确认了3个主角的性格"
  │
  └─ LLM 生成回复（此时已拥有丰富上下文）
       需要文档细节 → 调 read_document（一次 tool call）
```

### 与其他方案对比

| 方案 | 上下文丰富度 | Token 消耗 | 延迟 | 复杂度 |
|------|------------|-----------|------|--------|
| 纯 Chat（现有） | 低 | 少 | 快 | 低 |
| **主动注入（推荐）** | **中高** | **中** | **快** | **中** |
| Subagent (Solo) | 高 | 高 | 慢 | 高 |

### 实现方式

在 `buildContextMessages()` 中扩展：

```dart
List<Map<String, String>> buildContextMessages({
  required String systemPrompt,
  required List<ChatMessage> history,
  required String currentUserMessage,
  // 新增参数
  String? documentIndex,      // 项目文档概览
  String? memoryContext,      // 相关记忆
  String? otherChatSummaries, // 同项目其他对话摘要
}) {
  final messages = <Map<String, String>>[];
  
  // 现有
  messages.add({'role': 'system', 'content': systemPrompt});
  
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
  
  // ... 其余现有逻辑
}
```

### 文档摘要

注入的是**摘要**而非全文，节省 token。AI 需要细节时再调 `read_document`。

**摘要生成时机**：
- 每次文档修改后，异步调 LLM 生成摘要（几句话）
- 存入 `project.documents` 的元数据中（或独立表）

**摘要格式**：
```
大纲.md: 主角3人，非线性叙事，5章结构，第三章未完成
角色设定.md: 李明(内向→觉醒)、张华(外向→堕落)、王芳(智者)
第一章.md: 已完成，主角相遇场景，3200字
```

### 关键设计决策

| 决策 | 选择 | 理由 |
|------|------|------|
| 文档概览注入方式 | 摘要（非全文） | 全文太长，token 浪费 |
| 记忆注入方式 | 每次对话前自动搜索 | 比等 AI 调 search_memory 更可靠 |
| 其他对话摘要 | 自动注入最近 N 条 | 让 AI 知道项目整体进展 |
| 是否需要 subagent | 不需要 | 主动注入 + tool calling 已够用 |
| 注入顺序 | 文档概览 → 记忆 → 其他对话 | 文档最重要，记忆次之，其他对话补充 |

### Token 预算控制

三层注入 + 历史消息的 token 总量可能超出预期：

```
system prompt          ~500 token
文档概览（10篇摘要）    ~1500 token
相关记忆（5条）         ~500 token
其他对话摘要（5条）     ~1000 token
历史消息（20轮）        ~4000 token
─────────────────────────
总计                   ~7500 token  ← 每轮都付这个成本
```

**控制策略**：

- 注入上下文总量上限：2000 token（不含历史消息和 system prompt）
- 超出时按优先级截断：其他对话摘要 → 记忆 → 文档概览
- 记忆注入只取 `importance > 0.5` 的条目
- 文档概览超过 1000 token 时，只保留最近修改的文档摘要

---

## 7. 语音指令系统

### 指令识别方案

**采用关键词规则匹配，不引入本地 LLM。** 指令是封闭集合，关键词 + 模糊匹配（编辑距离）足够。

在 VoiceChatOrchestrator 的 ASR 结果处理链中，**先检查指令再发给 LLM**：

```dart
// 伪代码
final asrText = await asr.recognize(audio);
final command = parseVoiceCommand(asrText);
if (command != null) {
  executeCommand(command); // 切换模式/保存文档/切换主题...
} else {
  chatProvider.sendMessage(asrText); // 正常对话
}
```

### 指令匹配实现

```dart
enum VoiceCommand {
  switchToCreation,
  switchToExploration,
  switchToLearning,
  saveDocument,
  openDocument,
  continuePrevious,
  newTopic,
  undoChange,
  showDiff,
}

VoiceCommand? parseVoiceCommand(String text) {
  // 精确匹配 + 别名匹配 + 编辑距离模糊匹配
  if (text.matchAny(['切换创作', '开始创作', '创作模式'])) return VoiceCommand.switchToCreation;
  if (text.matchAny(['切换学习', '开始学习', '学习模式'])) return VoiceCommand.switchToLearning;
  if (text.matchAny(['保存文档', '存一下', '保存'])) return VoiceCommand.saveDocument;
  if (text.matchAny(['改了什么', '看看修改', '修改内容'])) return VoiceCommand.showDiff;
  // ... 更多纯操作指令
  return null; // 非指令，交给 LLM
}
```

### 内置指令

| 语音指令 | 动作 |
|----------|------|
| "切换到创作模式" / "开始创作" | 切换场景预设为创作 |
| "切换到学习模式" / "开始学习" | 切换场景预设为学习 |
| "保存文档" | 立即将文档同步到外部存储 |
| "打开{文档名}" | 在创作模式下切换当前编辑的文档 |
| "继续上次{关键词}" | 搜索历史记忆并切换主题 |
| "新建主题" / "新话题" | 创建新 Project |
| "撤回修改" | 文档版本回退 |
| "改了什么" / "看看修改" | 播报最近一次文档修改的 diff 摘要 |

**注意**：「收藏」和「整理为文档」不走语音指令匹配，而是 LLM 通过 tool calling 处理（`add_to_favorites` / `summarize_to_document`），因为需要理解上下文（"收藏这个"中的"这个"指什么）。

### 对话整理为文档

当用户觉得一次对话很有价值（如深入讨论了某个脑洞），让 AI 通过 tool calling 整理为文档。比语音指令匹配更准确——LLM 能理解上下文和整理范围。

**Tool 定义**：

```json
{
  "name": "summarize_to_document",
  "description": "将当前对话整理为文档保存。当用户说'整理一下'、'总结成文档'、'生成文档'时调用。",
  "parameters": {
    "type": "object",
    "properties": {
      "filename": {
        "type": "string",
        "description": "文档文件名，如'脑洞讨论_时间线设定.md'"
      },
      "content": {
        "type": "string",
        "description": "整理后的文档内容，结构清晰，去除口语化表达"
      }
    },
    "required": ["filename", "content"]
  }
}
```

**流程**：

```
用户说 "整理一下" 或 "总结成文档"
  │
  ├─ 1. LLM 调用 summarize_to_document(filename, content)
  │     - LLM 自行读取对话历史，生成结构化内容
  │     - 自动生成文件名或用户指定
  ├─ 2. App 调用 DocumentService 创建文档
  └─ 3. TTS 播报："已整理为文档：时间线设定.md"
```

**也适用于手机端**：对话页顶部菜单 → "整理为文档" 按钮

---

## 8. 本地小模型评估

### 结论：现阶段不引入本地 LLM

<100M 没有可用的通用 LLM。0.5B 参数的模型 Q4 量化后也至少 300M+。

### 各任务方案

| 任务 | 方案 | 体积 | 说明 |
|------|------|------|------|
| 指令识别 | 关键词规则匹配 | 0 | 指令是封闭集合，规则匹配足够 |
| 意图分类（指令 vs 对话） | 规则 + 启发式 | 0 | 先匹配指令，匹配不到则为对话 |
| ASR 矫正 | 不做 | 0 | SenseVoice 本身识别质量已够好 |
| 标题生成 | 调 API | 0 | 复用现有逻辑 |
| 记忆提取 | 调 API | 0 | 需要较高语言理解能力 |

### 未来考虑

如果出现 <100M 的可用端侧 LLM，可用于：
- ASR 后矫正（纠正错字/补标点/去口语化）
- 意图分类（更灵活地判断指令 vs 对话）
- 对话标题生成（替代 API 调用）

---

## 9. 用户资产持久化

### 问题

不管是数据库还是产出的文档，都是用户的资产，app 卸载后不能丢失。

### 方案：公共目录直存（推荐）

**核心思路**：数据库和文档直接存放在 Android 公共目录（类似 Windows 的 Documents 文件夹），卸载时不被清除，重装 app 后自动恢复。

```
/storage/emulated/0/Documents/VoiceChat/    ← 公共目录，卸载不影响
  ├── voicechat.db                          ← 数据库直接放这（Drift 指定路径打开）
  ├── projects/                             ← 主题文档
  │   └── {projectId}/
  │       ├── 大纲.md
  │       ├── 角色设定.md
  │       └── .versions/                    ← 文档版本快照
  │           └── 大纲_20260521_143000.md
  └── memories/                             ← 记忆数据（由数据库管理，此目录备用）
```

### 优势

- **无需双写**：只有一份文件，直接读写公共目录
- **无需定期导出**：数据库本身就是最新状态
- **无需恢复机制**：重装 app → 指向同一路径 → 数据自动恢复
- **用户可见**：文档在系统文件管理器中可见，用户可直接用其他 app 打开编辑
- **简洁可靠**：没有同步逻辑，不会出现数据不一致

### 实现方式

**Kotlin 端获取公共目录：**

```kotlin
val documentsDir = Environment.getExternalStoragePublicDirectory(
    Environment.DIRECTORY_DOCUMENTS  // → /storage/emulated/0/Documents
)
val appDir = File(documentsDir, "VoiceChat")
appDir.mkdirs()
```

**Dart 端打开数据库：**

```dart
// 通过 MethodChannel 从 Kotlin 获取公共目录路径
final publicDir = await platform.invokeMethod('getPublicStorageDir');
// → /storage/emulated/0/Documents/VoiceChat

final db = LazyDatabase(() => NativeDatabase.file(
  File('$publicDir/voicechat.db'),
));
```

### 权限要求

| Android 版本 | 权限 | 说明 |
|-------------|------|------|
| Android 10 (API 29) | `READ_EXTERNAL_STORAGE` + `WRITE_EXTERNAL_STORAGE` | AndroidManifest 中加 `requestLegacyExternalStorage=true` |
| Android 11+ (API 30+) | `MANAGE_EXTERNAL_STORAGE` | 需用户在系统设置中手动授权"所有文件访问权限" |

**Android 11+ 授权流程：**

1. 检测 `Environment.isExternalStorageManager()`
2. 未授权 → 跳转系统设置页 `Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION`
3. 用户授权后即可读写公共目录

**权限门槛处理**：

`MANAGE_EXTERNAL_STORAGE` 需要用户在系统设置授权"所有文件访问权限"，这是一个吓人的权限弹窗，很多用户会拒绝。

- **默认**：数据存 app 私有目录（无需特殊权限，但卸载丢失）
- **设置页**：提供"数据迁移到公共目录"选项，明确告知"防止卸载丢失数据"后再请求权限
- **迁移**：授权后自动将现有数据复制到公共目录，后续直接读写公共目录

### 未来扩展

- **导出功能**：后续可在设置页增加"导出全部数据"（打包为 zip 供分享/备份）
- **云同步**：公共目录 + 云盘自动同步 = 免费"云备份"

---

## 10. 现状与差距分析

### 已有基础

| 能力 | 现状 | 文件 |
|------|------|------|
| Project 体系 | systemPrompt / documents / summary | `domain/models/project.dart` |
| Chat 归属 Project | 已有主题隔离 | `database/tables.dart` |
| Tool Calling | `read_document` + `web_search` | `data/repositories/chat_repository/chat_stream.dart` |
| 语音状态机 | VoiceChatOrchestrator 完整 | `providers/voice_chat_orchestrator.dart` |
| 消息摘要 | chatSummary / projectSummary | `domain/models/message.dart` |
| 蓝牙耳机 | MediaSession + 前台 Service + 静音 AudioTrack | `android/.../VoiceChatService.kt` |
| ASR | SherpaOnnx VAD + SenseVoice | `services/sherpa_onnx_vad_asr_service.dart` |
| TTS | Android 原生 TTS + MethodChannel | `services/tts_service.dart` |
| 废话过滤 | NonsenseFilterService | `services/nonsense_filter_service.dart` |
| 打断机制 | BargeInDetectionService | `services/barge_in_detection_service.dart` |

### 缺失部分

| 缺失 | 影响范围 |
|------|----------|
| 场景预设系统 | 三种场景无法差异化处理，用户无法自定义 |
| 文档写操作工具 | 创作模式无法产出文档 |
| 文档版本管理 + diff 查看 | 修改出错无法恢复和对比 |
| 主动上下文注入 | AI 缺乏项目全局理解，每次需用户手动提及背景 |
| 长期记忆系统 | 跨主题无法检索历史 |
| 记忆检索（关键词 / 向量） | "上次聊的" 无法匹配 |
| 学习模式反问 | 无法实现苏格拉底式引导 |
| 语音指令系统 | 息屏无法操作文档/切换模式 |
| 公共目录持久化 | 卸载丢失所有数据 |

---

## 11. 实施优先级

| 阶段 | 内容 | 理由 |
|------|------|------|
| **P0** | 文档写操作工具 + 版本快照 + diff | 创作模式核心，已有 read_document 基础 |
| **P1** | 场景预设系统（含预设列表 + Project 关联） | 三种场景差异化的基础 |
| **P2** | 记忆系统（Memories 表 + 关键词搜索 + 摘要提取） | 主动注入的数据来源，先有记忆才能注入 |
| **P3** | 主动上下文注入（文档概览 + 记忆 + 其他对话摘要） | 依赖 P2，让 AI 拥有项目全局理解 |
| **P4** | 向量检索（Embedding 独立配置 + cosine similarity） | 依赖 P2，关键词体验无法容忍时升级 |
| **P5** | 学习模式 + ask_question 异步 tool 回调 | 需架构变更：Orchestrator ↔ ChatStreamMixin 回调 |
| **P6** | 语音指令系统（纯操作指令，规则匹配） | 提升息屏体验 |
| **P7** | 公共目录直存（数据库+文档移至公共目录） | 卸载不丢数据 |

---

## 12. 风险与缓解

| 风险 | 影响 | 缓解措施 | 优先级 |
|------|------|----------|--------|
| **学习模式 JSON 输出不稳定** | 解析失败，体验灾难 | 用 function calling（`ask_question` tool）替代 prompt 约束 JSON，格式可靠性由 API 保证 | 已解决 |
| **确认机制状态机复杂** | VoiceChatOrchestrator 需增加 waitingConfirmation 状态，打断/超时/取消逻辑复杂 | V1 不做确认机制，版本快照兜底，用户"撤回"即可 | 已解决 |
| **Token 消耗过大** | 三层注入 + 历史消息每轮 ~7500 token，成本高 | 注入总量上限 2000 token，按优先级截断，记忆只取 importance > 0.5 | 已设计 |
| **记忆噪声累积** | AI 自动提取的记忆可能不准，长期累积垃圾记忆污染上下文 | 记忆设 TTL（30 天未检索自动降权）；只注入 importance > 0.5；提供"查看 AI 看到的记忆"预览 | 需实现 |
| **Android 11+ 权限门槛** | MANAGE_EXTERNAL_STORAGE 弹窗吓人，用户可能拒绝 | 默认存 app 私有目录，设置页提供"迁移到公共目录"选项，明确告知好处后再请求权限 | 已设计 |
| **文档并发冲突** | 用户在其他 app 编辑文档后，AI 覆盖写入丢用户修改 | 写入前检测文件修改时间，与快照不一致时提示"文档已被手动修改，确认覆盖？" | 需实现 |
| **记忆 API 成本** | 每次自动生成记忆额外调一次 LLM（非流式） | 控制频率（每 5 轮而非每轮）；仅生成摘要时触发 | 需实现 |
| **文档摘要存储** | Project.documents 是 List\<String\>，无法存摘要 | 新增 document_metas 表（filename, summary, lastModified） | 需实现 |
| **记忆生成并发** | 对话结束后立刻调 LLM 提取记忆，与后续对话的流式调用并发 | debounce（对话结束后 3 秒无新输入才触发），或只在退出对话模式/切换话题时触发 | 需实现 |
| **DI 注入遗漏** | MemoryService/DocumentService 未注入 ChatStreamMixin | 通过 ChatRepository 构造函数传递，或 get_it lazy singleton | 需实现 |
| **AI 写文档后 UI 不刷新** | ProjectProvider.documents 不自动更新 | tool 执行完后回调 ProjectRepository.addDocument() 或 ProjectProvider.refresh() | 需实现 |
| **ScenarioPreset 存储** | 预设数据未确定存储方式 | JSON 文件 + 内置预设：内置预设用 dart const，自定义预设存 JSON 文件到公共目录 | 需实现 |
