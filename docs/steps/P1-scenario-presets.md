# P1：场景预设系统

> 依赖：无 | 前置：现有 Project 模型
> 数据库迁移：v8 → v9 | 预估新增文件：4 | 预估修改文件：5
> ⚠️ 基于 P0 重构后的代码基线（schemaVersion=8，工具机制已拆分为 ToolDefinitions + ToolExecutor）

---

## 执行须知

- **主文档**：开始前阅读 `docs/feature-design.md` 第 2 章（场景预设系统）
- **步骤必须按序执行**：Step 1→2→3→4→5→6→7
- **Step 3（自定义预设存储）V1 可跳过**：先只用内置预设，后续补自定义
- **关键现有代码**：
  - `lib/database/tables.dart` — Projects 表当前字段：id, name, systemPrompt, summary, model, temperature, documentsJson, updatedAt, createdAt
  - `lib/domain/models/project.dart` — Project 类当前无 sceneType 字段
  - `lib/services/tool_definitions.dart` — ToolDefinitions.getEnabledTools() 当前根据 project.documents 和 searchEnabled 判断工具
  - `lib/services/tool_executor.dart` — ToolExecutor.execute() 处理工具执行
  - `lib/data/repositories/chat_repository/chat_stream.dart` — ChatStreamMixin 通过 ToolDefinitions + ToolExecutor 驱动工具调用
- **前置 P0 产出**：P0 重构后架构已变：工具定义在 ToolDefinitions，工具执行在 ToolExecutor，ChatStreamMixin 不再直接持有 DocumentService/DiffService

---

## 目标

创建可扩展的场景预设系统，用户创建主题时选择预设，预设决定提示词、工具集和交互策略。

---

## 步骤清单

### Step 1：SceneType 枚举 + SceneTemplate 模型

**文件**：`lib/domain/models/scene_template.dart`（新建）

```dart
enum SceneType { creative, casual, learning, coding, translation, roleplay }

class SceneTemplate {
  final SceneType type;
  final String label;
  final String description;
  final String defaultPrompt;
  final Set<String> enabledTools;
  final bool requiresConfirmation;
  final bool proactiveQuestioning;
  final OutputFormat outputFormat;
  final String icon;
  final List<PromptField> promptFields; // 结构化提示词字段
}

class PromptField {
  final String key;          // 如 "synopsis", "style", "goal", "level"
  final String label;        // 如 "故事梗概"、"写作风格"
  final String placeholder;  // 占位提示文本
  final bool multiline;      // 是否多行
  final bool required;       // 是否必填
}
```

**各预设的 promptFields 定义**：

| 预设 | 字段 |
|------|------|
| 创作 | 故事梗概(key:synopsis,必填) + 写作风格(key:style) |
| 探索 | 关注领域(key:focus) |
| 学习 | 学习目标(key:goal,必填) + 当前水平(key:level) |
| 编程 | 项目描述(key:description) + 技术栈(key:techStack) |
| 翻译 | 源语言(key:from) + 目标语言(key:to) |
| 角色扮演 | 角色设定(key:character,必填) |

**注意**：主文档第 2 节定义了更丰富的 `ScenarioPreset`（含 TtsStrategy、MemoryBehavior 等），V1 使用此处的 `SceneTemplate` 简化版，后续按 ScenarioPreset 演进。枚举名统一用 `SceneType`。

### Step 2：内置预设定义

**文件**：`lib/config/scene_templates.dart`（新建）

- 定义 6 种内置预设（创作/探索/学习/编程/翻译/角色扮演）
- 每种预设包含完整的 systemPrompt 和 enabledTools
- 用 `const` 定义，不需要持久化

### Step 3：自定义预设存储

**方案**：JSON 文件 + 内置预设

- 内置预设：dart const，不可编辑
- 自定义预设：存 JSON 文件到 `Documents/VoiceChat/presets/`
- 用户可从内置预设"复制"→ 修改 → 保存为自定义预设
- 自定义预设可编辑/删除

**文件**：`lib/services/preset_service.dart`（新建）
- loadPresets() → 合并内置 + 自定义
- saveCustomPreset(preset) → 写 JSON 文件
- deleteCustomPreset(id) → 删 JSON 文件

### Step 4：Projects 表扩展

**文件**：`lib/database/tables.dart`（修改）

Projects 表新增字段：
```dart
TextColumn get sceneType => textEnum<SceneType>().named('scene_type')
    .withDefault(const Constant('casual'))();
```

**迁移**：schema version +1（v8→v9），添加 scene_type 列，默认值 'casual'；添加 prompt_fields_json 列，默认 null。

**文件**：`lib/domain/models/project.dart`（修改）
- Project 类新增 sceneType 字段

### Step 5：创建项目 UI 增加场景选择

**文件**：
- `lib/screens/project_list_screen.dart`（修改）— 创建项目对话框增加场景选择
- 新建场景选择 Widget：卡片式选择，展示预设名+描述+图标

**逻辑**：
- 选择预设后自动填充 systemPrompt 和工具集
- 创建后 sceneType 存入 Projects 表
- 提示词仍可在项目详情中微调

### Step 6：工具启用改为场景感知

**文件**：`lib/services/tool_definitions.dart`（修改）

⚠️ **架构变更**：P0 重构后，`_getEnabledTools()` 不在 ChatStreamMixin 中，而是 `ToolDefinitions.getEnabledTools()` 静态方法。

`ToolDefinitions.getEnabledTools()` 改为根据 project.sceneType 查询预设的 enabledTools：

```dart
static List<oai.Tool> getEnabledTools(
  Project project, {
  required bool searchEnabled,
}) {
  final preset = sceneTemplates[project.sceneType];
  final tools = <oai.Tool>[];
  for (final toolName in preset.enabledTools) {
    switch (toolName) {
      case 'read_document':
        tools.add(readDocumentTool);
      case 'create_document':
        tools.add(createDocumentTool);
      case 'update_document':
        tools.add(updateDocumentTool);
      case 'list_documents':
        tools.add(listDocumentsTool);
      case 'summarize_to_document':
        tools.add(summarizeToDocumentTool);
      case 'web_search':
        if (searchEnabled) tools.add(webSearchTool);
      // P2 阶段新增：
      // case 'search_memory': tools.add(searchMemoryTool);
      // case 'add_to_favorites': tools.add(addToFavoritesTool);
      // P5 阶段新增：
      // case 'ask_question': tools.add(askQuestionTool);
    }
  }
  return tools;
}
```

同时修改 `chatStreamWithTools()` 中的调用，将 `searchEnabled` 传入。

### Step 7：场景切换 UI

**文件**：
- `lib/screens/project_detail_screen.dart`（修改）— 项目详情中可切换场景
- 切换场景 → 更新 project.sceneType → 提示词可选重新应用

### Step 8：结构化提示词编辑 UI

**文件**：
- `lib/widgets/structured_prompt_editor.dart`（新建）— 根据 SceneTemplate.promptFields 动态生成输入字段
- `lib/screens/project_detail_screen.dart`（修改）— 替换原有的大空白输入框

**替换现有 edit_prompt_dialog.dart**：

- 原来：一个巨大空白 TextField，光标在正中间，用户不知道写什么
- 新的：根据 sceneType 查询预设的 promptFields，每个字段渲染一个带 label + placeholder 的输入框
- 每个字段旁有麦克风按钮（语音输入直接填入该字段）
- 用户填写后，app 自动拼装为 system prompt：
  ```
  你是创作助手。
  【故事梗概】{synopsis}
  【写作风格】{style}
  {defaultPrompt的剩余部分}
  ```

**存储方式**：Project.systemPrompt 仍存最终拼装结果。同时 Project 新增 `promptFieldsJson` 字段存各字段的原始值，便于回填编辑：

```dart
// Projects 表新增
TextColumn get promptFieldsJson => text().named('prompt_fields_json').nullable()();
// 存储格式：{"synopsis": "...", "style": "..."}
```

---

## 测试

- SceneTemplate 模型测试
- PresetService 存储测试（JSON 读写）
- 场景感知工具启用逻辑测试

---

## 验证

```bash
dart format . && flutter analyze && flutter test
dart run drift_dev schema generate
dart run build_runner build --delete-conflicting-outputs
```
