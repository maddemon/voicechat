# 设置界面重构计划

## 当前状态分析

### 现状问题
- [settings_screen.dart](file:///d:/Repos/LLM/lib/screens/settings_screen.dart) 是一个单一长页面，所有配置卡片堆在一个 `ListView` 里滚动，没有分组、没有层级导航
- 配置卡片之间通过 `SizedBox(height: 16.0)` 分隔，非常粗糙
- 导航返回直接用 `context.go('/chat')`，不标准
- 缺少反馈、隐私政策、用户协议等常规设置项

### 现有文件结构
| 文件 | 职责 |
|------|------|
| `lib/screens/settings_screen.dart` | 设置主页面（StatefulWidget，管理所有表单控制器和状态） |
| `lib/screens/settings/deepseek_config_card.dart` | LLM API Key + 模型选择 |
| `lib/screens/settings/asr_config_card.dart` | ASR 语言选择 + 模型状态 |
| `lib/screens/settings/tts_config_card.dart` | TTS 开关 + 语速 |
| `lib/screens/settings/search_config_card.dart` | 搜索引擎选择 + API Key |
| `lib/screens/settings/embedding_config_card.dart` | Embedding 提供商 + API Key + 模型 |
| `lib/screens/settings/about_card.dart` | 当前仅显示 "关于 VoiceChat v0.1.0"，极度简陋 |
| `lib/screens/settings/status_badge.dart` | 通用状态标记组件 |
| `lib/domain/models/settings.dart` | `AppSettings` 扁平类（~25个字段）+ 枚举定义 |
| `lib/providers/settings_provider.dart` | 管理设置状态，通过 `FlutterSecureStorage` 持久化 |

---

## 方案设计

### 一、设置页面重构：分组 List → 详情子页/弹窗

#### 1.1 路由方案

设置主页 + 子页面采用独立路由，push/pop 导航，不嵌套参数化路由：

```dart
// 新增路由（lib/app.dart），在 ShellRoute 内注册
GoRoute(
  path: '/settings',
  pageBuilder: ...  // 设置入口页
),
GoRoute(
  path: '/settings/llm',           // 大模型配置
  pageBuilder: ...
),
GoRoute(
  path: '/settings/voice',         // 语音交互
  pageBuilder: ...
),
GoRoute(
  path: '/settings/search',        // 搜索与嵌入
  pageBuilder: ...
),
GoRoute(
  path: '/settings/favorites',     // 收藏夹（独立于记忆）
  pageBuilder: ...
),
GoRoute(
  path: '/settings/memory',        // 长期记忆管理
  pageBuilder: ...
),
GoRoute(
  path: '/settings/about',         // 关于
  pageBuilder: ...
),
GoRoute(
  path: '/settings/about/user-agreement',   // 用户协议
  pageBuilder: ...
),
GoRoute(
  path: '/settings/about/privacy-policy',   // 隐私政策
  pageBuilder: ...
),
```

- 子页面通过 `context.push('/settings/xxx')` 进入，AppBar 自带返回箭头 `context.pop()`
- `/settings/about/user-agreement` 和 `/settings/about/privacy-policy` 通过 `/settings/about` 页内的 ListTile 进入

#### 1.2 分组方案

设置主页面变为一个二级导航入口页，不再直接承载配置表单：

| 分组 | 图标 | 目标 | 说明 |
|------|------|------|------|
| **大模型配置** | `auto_awesome` | 子页面 `/settings/llm` | DeepSeek API Key、模型选择、深度思考开关、上下文注入开关 |
| **语音交互** | `record_voice_over` | 子页面 `/settings/voice` | ASR、TTS、VAD、打断延迟、音频检测、最大录音时长、声音提示 |
| **搜索与嵌入** | `search` | 子页面 `/settings/search` | 搜索引擎、Embedding 提供商 + API Key + 模型 |
| **收藏夹** | `star` | 子页面 `/settings/favorites` | 用户收藏的 LLM 回复，按 project 筛选，列表显示摘要，详情显示全文 |
| **长期记忆** | `psychology` | 子页面 `/settings/memory` | AI 长期记忆列表，按 project 筛选，可编辑、删除单条 |
| **意见反馈** | `feedback` | 弹窗（BottomSheet） | 填写反馈 → 发送 Email |
| **隐私与权限** | `shield` | 子页面 `/settings/privacy` | 麦克风权限、通知权限等 |
| **关于** | `info` | 子页面 `/settings/about` | 版本号、用户协议、隐私政策、开源许可 |

#### 1.3 文件结构

```
lib/screens/settings/
├── settings_screen.dart          # 重写：分组 List 入口页
├── settings_llm_screen.dart      # 大模型配置子页
├── settings_voice_screen.dart    # 语音交互子页
├── settings_search_screen.dart   # 搜索与嵌入子页
├── settings_about_screen.dart    # 关于子页
├── settings_feedback_sheet.dart  # 反馈 BottomSheet
├── settings_user_agreement.dart  # 用户协议页
├── settings_privacy_policy.dart  # 隐私政策页
├── deepseek_config_card.dart     # 保留（移入 llm 子页）
├── asr_config_card.dart          # 保留（移入 voice 子页）
├── tts_config_card.dart          # 保留（移入 voice 子页）
├── search_config_card.dart       # 保留（移入 search 子页）
├── embedding_config_card.dart    # 保留（移入 search 子页）
├── about_card.dart               # 保留重构
└── status_badge.dart             # 保留
```

新增独立页面（非 settings 目录下）：
```
lib/screens/
├── favorites_screen.dart         # 重写：收索引表，按 project 筛选，summary + 详情
├── memory_list_screen.dart       # 修改：过滤掉收藏，增加 project 筛选
```

新增数据层：
```
lib/database/daos/
├── memory_dao.dart               # 保留，不变
└── favorite_dao.dart             # 新建：Favorites 表 CRUD

lib/domain/models/
├── memory.dart                   # 保留，不变
└── favorite.dart                 # 新建：Favorite 模型（含 summary + content）
```

#### 1.4 入口页 UI 设计

```dart
// SettingsScreen 使用 ListView + ListTile 分组
// 每组用 Card 包裹，内部为多个 ListTile
// 点击 ListTile → context.push('/settings/xxx') 或 showModalBottomSheet
```

按功能分组的 List，每组标题带 Section Header，每个 item 是 `ListTile` 带标题、副标题、图标和右侧箭头。

#### 1.5 自动保存逻辑

各子页面独立持有自己的 `TextEditingController` 和本地状态（滑块值等），`dispose` 时清理。

`_scheduleAutoSave` 防抖 + `_doSave` 保存逻辑抽取为公共 mixin 或工具方法，各子页面复用。

保存的副作用（TTS speed 变化后通知 TtsProvider、search config 变化后通知 ChatProvider）在各子页面各自的 `_doSave` 中处理。

---

### 二、收藏与记忆分离

#### 2.1 问题根因

当前收藏和记忆共用 `memories` 表，通过 `source = user_favorite` 和 `type = favorite` 区分。这导致：

1. **`search_memory` 工具搜索范围包含收藏**——AI 对话时自动注入的上下文混杂了收藏内容
2. **`add_to_favorites` tool 描述为"收藏即记忆"**——AI 混淆了"记住规则"和"收藏回复"
3. **收藏没有 project 隔离**——FavoritesScreen 全局加载不过滤 project
4. **收藏没有 summary 字段**——LLM 回复全文较长，列表显示不清晰

#### 2.2 分离方案

**收藏（Favorites）**——新建 `favorites` 表，纯个人书签，不注入 LLM 上下文

| 字段 | 类型 | 说明 |
|------|------|------|
| `id` | TEXT PK | UUID |
| `project_id` | TEXT | 所属项目，可为 null（跨项目收藏） |
| `summary` | TEXT | 摘要，列表显示用（新增） |
| `content` | TEXT | LLM 回复全文 |
| `source_message_id` | TEXT | 关联的原消息 ID |
| `created_at` | DATETIME | 收藏时间 |

```dart
// 新建模型 lib/domain/models/favorite.dart
class Favorite {
  final String id;
  final String? projectId;
  final String summary;
  final String content;
  final String? sourceMessageId;
  final DateTime createdAt;
}
```

**FavoritesScreen** 界面：
- 列表页：每项显示 `summary`（而非全文），标题 + 摘要截断
- 点击打开详情页：展示完整 `content`
- 顶部下拉筛选 project
- 保留导出 markdown 功能

**记忆（Memory）**——保留现有 `memories` 表，AI 长期知识库

| 字段 | 当前 | 变更 |
|------|------|------|
| `source` | chat_summary / user_favorite / user_note / document | 移除 user_favorite（数据迁移到新表） |
| `type` | profile / fact / preference / summary / insight / favorite | 移除 favorite 枚举值 |
| `content` | 保持不变 | 通常简短，不需要 summary |

**MemoryListScreen** 界面：
- 过滤掉 `source == 'user_favorite'` 的记录
- 顶部下拉筛选 project
- 保持现有编辑/删除功能

#### 2.3 数据迁移

已有收藏数据从 `memories` 表迁移到新 `favorites` 表：

```sql
-- 迁移逻辑（在 AppDatabase 升级脚本中执行）
INSERT INTO favorites (id, project_id, summary, content, source_message_id, created_at)
SELECT id, project_id, content, content, source_id, created_at
FROM memories
WHERE source = 'user_favorite';
```

注意：旧数据中 `content` 即是全文，因没有 summary，迁移时 `summary = content` 作为降级方案。

#### 2.4 新增 `add_to_memory` 工具

在现有 `memories` 表中新增 `source = user_note` 类型的记忆条目。

```dart
// tool_definitions.dart 新增
static oai.Tool get addToMemoryTool => oai.Tool.function(
  name: 'add_to_memory',
  description: '记录长期记忆。当用户说"记住这个"、"记住规则"、"我偏好xxx"、"我的习惯是xxx"时，'
      '将用户明确要求记住的信息写入长期记忆。记忆内容会被 AI 在后续对话中通过 search_memory 检索使用。',
  parameters: {
    'type': 'object',
    'properties': {
      'content': {
        'type': 'string',
        'description': '要记住的内容，如"用户偏好简洁的回答风格"',
      },
      'keywords': {
        'type': 'string',
        'description': '关键词，逗号分隔，便于后续检索',
      },
    },
    'required': ['content'],
  },
);
```

```dart
// tool_executor.dart 新增执行分支
case 'add_to_memory':
  final content = args['content'] as String;
  final keywords = args['keywords'] as String?;
  await _memoryService.storeMemories(
    projectId: project.id,
    memories: [Memory(
      projectId: project.id,
      type: MemoryType.preference, // AI 可自行判断类型
      content: content,
      keywords: keywords,
      source: MemorySource.userNote,
    )],
    source: MemorySource.userNote,
  );
  return '已记住：$content';
```

#### 2.5 工具职责划分

| 工具 | 用户意图 | 写入目标 | 是否注入 LLM 上下文 |
|------|---------|---------|-------------------|
| `add_to_favorites` | "收藏这条回复"、"这个很有用" | favorites 表 | ❌ 不注入 |
| `add_to_memory` | "记住这个规则"、"我偏好xxx" | memories 表（source=user_note） | ✅ 通过 search_memory 注入 |
| `search_memory` | AI 检索长期记忆 | 只搜 memories 表 | 搜索结果直接注入 |

#### 2.6 `add_to_favorites` 工具改造

已有工具，写 `favorites` 表，不再写 `memories` 表：

```dart
// tool_definitions.dart 修改描述
name: 'add_to_favorites',
description: '将重要内容加入收藏夹。当用户说"收藏这个"、"保存这段"时调用。'
    '收藏是用户个人书签，不用于 AI 长期记忆。',

// tool_executor.dart 改为写 favorites 表
case 'add_to_favorites':
  final content = args['content'] as String;
  final summary = _truncateSummary(content); // 取前 N 字作为摘要
  await _favoriteService.addFavorite(
    projectId: project.id,
    summary: summary,
    content: content,
    ...
  );
```

#### 2.7 `ChatProvider.addFavorite` 改造

[chat_provider.dart](file:///d:/Repos/LLM/lib/providers/chat_provider.dart#L96-L100) 中 UI 级别的收藏按钮也需改为写新 `favorites` 表。

---

### 三、AppSettings 模型：是否嵌套化？

#### 3.1 当前：扁平结构

```dart
class AppSettings {
  String deepseekApiKey;     // LLM
  String model;              // LLM
  bool deepThinkingEnabled;  // LLM
  bool contextInjectionEnabled; // LLM
  
  bool ttsEnabled;           // Voice
  double ttsSpeed;           // Voice
  AsrEngine asrEngine;       // Voice
  int interruptDelayMs;      // Voice
  double audioDetectionThreshold; // Voice
  int maxRecordingDurationMs; // Voice
  // ... 等 25+ 字段平铺
}
```

#### 3.2 方案对比

| 方案 | 优点 | 缺点 |
|------|------|------|
| 保持扁平 | 改动面小，序列化简单，所有读取处不变 | 代码组织不够清晰 |
| 嵌套化 | 与 UI 分组对应，结构清晰 | toMap/fromMap 需递归，30+ 处读取需改路径 |

#### 3.3 结论

**保留现有扁平 AppSettings 结构**，理由：
1. 当前通过 `toMap` → JSON → `FlutterSecureStorage` 序列化，嵌套化需要改写序列化逻辑
2. 所有读取 `settings.xxx` 的地方（约 30+ 处）都需要改为 `settings.voice.xxx`
3. `copyWith` 嵌套调用链变长
4. 收益有限——仅是代码组织层面的改进，不影响用户可见功能

如果未来 AppSettings 继续膨胀（>40 字段），届时再做拆分更有价值。

---

### 四、新增功能

#### 4.1 意见反馈 → Email 方案

- 用户填写反馈表单（主题、内容、可选联系方式）
- 使用 `url_launcher` 包打开系统邮件客户端（`mailto:` 协议）
- 邮件内容预填充表单数据
- 需要新增依赖：`url_launcher`

```dart
// 反馈表单字段
- 反馈类型：问题反馈 / 功能建议 / 其他
- 反馈内容（必填）
- 联系方式（可选，邮箱）
```

#### 4.2 关于 → 用户协议 & 隐私政策

- 两个独立的静态内容页面（`settings_user_agreement.dart` / `settings_privacy_policy.dart`）
- 内容为 Markdown/纯文本，使用 AppBar + SingleChildScrollView
- 可以内嵌在应用中，也可以通过 `url_launcher` 打开外部链接（如 GitHub Pages）

#### 4.3 隐私与权限

- 列出应用使用的权限：麦克风、存储、蓝牙
- 显示每个权限的授权状态
- 提供跳转系统设置的入口（使用 `permission_handler` 或 `app_settings` 包）
- `permission_handler: ^11.3.0` 已存在于 `pubspec.yaml`，无需新增

---

## 实施步骤

### Step 1: 准备工作
- [ ] 添加 `url_launcher` 依赖到 `pubspec.yaml`
- [ ] `flutter pub get`

### Step 2: 数据层：收藏与记忆分离
- [ ] 在 `database/tables.dart` 新增 `Favorites` 表定义
- [ ] 在 `AppDatabase` 注册新表，编写 schemaVersion 17 迁移脚本（复制 user_favorite 数据到 favorites 表）
- [ ] 新建 `database/daos/favorite_dao.dart`：CRUD + 按 project 查询 + 按 id 删除
- [ ] 新建 `domain/models/favorite.dart`：含 summary、content、projectId
- [ ] 新建 `services/favorite_service.dart`：封装 FavoriteDao，可选带 Embedding
- [ ] `domain/models/memory.dart` 移除 `MemoryType.favorite` 枚举值
- [ ] `database/tables.dart` 中 memories 表不变，后续迁移清理旧数据

### Step 3: 重构 SettingsScreen 为分组入口页
- [ ] 重写 `lib/screens/settings_screen.dart`：用 `ListView` 展示分组 `ListTile`
- [ ] 每个分组 item 点击后 `context.push('/settings/xxx')` 或 `showModalBottomSheet`
- [ ] 移除原有的所有配置卡片代码
- [ ] 提取 `_scheduleAutoSave` 为公共 mixin 供子页面复用

### Step 4: 创建子页面
- [ ] `settings_llm_screen.dart`：整合 `DeepseekConfigCard` + 深度思考开关 + 上下文注入开关
- [ ] `settings_voice_screen.dart`：整合 `AsrConfigCard` + `TtsConfigCard` + 打断延迟/音频检测/录音时长滑块
- [ ] `settings_search_screen.dart`：整合 `SearchConfigCard` + `EmbeddingConfigCard`
- [ ] `settings_about_screen.dart`：版本号 + 用户协议入口 + 隐私政策入口

### Step 5: 新增反馈功能
- [ ] 创建 `settings_feedback_sheet.dart`（BottomSheet 表单）
- [ ] 表单字段：类型（下拉）、内容（必填）、联系方式（选填）
- [ ] 提交按钮 → 调用 `launchUrl(Uri.parse('mailto:...'))` 打开系统邮件

### Step 6: 新增用户协议 & 隐私政策页面
- [ ] `settings_user_agreement.dart`
- [ ] `settings_privacy_policy.dart`

### Step 7: 重写收藏夹与记忆管理
- [ ] 重写 `favorites_screen.dart`：从新 favorites 表读取，列表显示 summary，点击看详情，按 project 筛选
- [ ] 修改 `memory_list_screen.dart`：过滤掉 `source = user_favorite`，增加按 project 筛选
- [ ] 新增 `settings_favorites_screen.dart` 作为设置入口 → 跳转到收藏页
- [ ] 新增 `settings_memory_screen.dart` 作为设置入口 → 跳转到记忆管理页
- [ ] （可选）从 `Memories` 表中物理删除 `source = user_favorite` 的旧数据

### Step 8: 新增 `add_to_memory` 工具 & 改造 `add_to_favorites`
- [ ] `tool_definitions.dart`：新增 `addToMemoryTool` 定义，修改 `addToFavoritesTool` 描述
- [ ] `tool_executor.dart`：新增 `add_to_memory` 执行分支（写 memories 表），改造 `add_to_favorites` 执行分支（写 favorites 表）
- [ ] `tool_call_status.dart`、`tool_definitions.dart` 中的 `displayNames`/`displayIcons` 补充新工具
- [ ] `scene_templates.dart` 各场景模板中启用 `add_to_memory` 工具
- [ ] `ChatProvider.addFavorite` 改为写 favorites 表
- [ ] `ChatProvider` 中新增引用 `FavoriteService`（通过 getIt 获取）

### Step 9: 更新路由
- [ ] 在 `lib/app.dart` 添加所有新路由
- [ ] 更新 `_swipeDisabledRoutes`：改为前缀匹配逻辑，覆盖 `/settings/*`、`/document-viewer?*`、`/diff-viewer?*`

### Step 10: 验证
- [ ] `dart run build_runner build --delete-conflicting-outputs`（重新生成 drift/mock 代码）
- [ ] `dart format .`
- [ ] `flutter analyze`（无错误）
- [ ] `flutter test`（全部通过）
- [ ] 手动测试：各子页面导航、收藏/记忆 CRUD、反馈邮件、权限跳转

---

## 风险与注意事项

1. **状态管理**：目前 `SettingsScreen` 持有所有 `TextEditingController` 和滑块状态，拆分后各子页面各自持有自己的 Controller，需确保子页面 dispose 时正确清理
2. **密码可见性**：API Key 的 `obscureApiKey` 状态需在各子页面独立管理
3. **自动保存**：`_scheduleAutoSave` 防抖逻辑提取为公共 mixin，各子页面复用。保存的副作用（TTS speed 变化通知 TtsProvider、search config 变化通知 ChatProvider）在各子页面各自的 `_doSave` 中处理
4. **向后兼容**：路由变更后，所有 `context.go('/settings')` 的地方需确认行为不变。当前有两处（[app_sidebar.dart](file:///d:/Repos/LLM/lib/widgets/app_sidebar.dart#L223) 和 [app_drawer.dart](file:///d:/Repos/LLM/lib/widgets/app_drawer.dart#L127)）
5. **Swipe disabled**：`_swipeDisabledRoutes` 需改为前缀匹配，不能继续用精确匹配。同时需要处理 `/document-viewer?documentId=xxx` 和 `/diff-viewer?documentId=xxx` 的 query parameter 变体
6. **数据库迁移**：schemaVersion 16→17，新增 `favorites` 表 + 复制旧 user_favorite 数据。`Memories` 表中的旧数据可在确认迁移成功后选择性清理
7. **`build_runner` 重新生成**：新增表/DAO 后必须运行 `dart run build_runner build --delete-conflicting-outputs`，否则 drift 代码生成会失败