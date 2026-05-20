# Phase 4：Project 系统

> 目标：支持创建/切换不同主题的对话空间。
> 预估时间：2-3 天
> **状态：✅ 已完成（含 drift 数据库、Chat 模型、摘要体系）**

---

## 4.1 drift 数据库

### 4.1.1 表定义

- [x] `Projects` 表：id, name, systemPrompt, summary, model, temperature, documents, createdAt, updatedAt
- [x] `Messages` 表：id, chatId, role, content, timestamp, audioPath
- [x] `Chats` 表：id, projectId, title, summary, createdAt, updatedAt（v2 迁移新增）
- [x] 外键约束 + ON DELETE CASCADE
- [x] 索引：idx_messages_project_time

**文件**: [lib/database/tables.dart](file:///d:/Repos/LLM/lib/database/tables.dart)

### 4.1.2 数据库初始化与迁移

- [x] `AppDatabase` 使用 `@DriftDatabase` 注解
- [x] `schemaVersion => 4`（含 3 次迁移）
- [x] 迁移逻辑：
  - v1→v2: 新增 `Chats` 表，Messages 新增 `chat_id` 字段，自动为现有 Project 创建默认 Chat
  - v2→v3: 新增 `Chats.summary` 和 `Projects.summary`
  - v3→v4: Messages 表重构（chat_id 替代 project_id 作为直接关联）
- [x] 生成 drift 代码：`dart run build_runner build --delete-conflicting-outputs`

**文件**: [lib/database/database.dart](file:///d:/Repos/LLM/lib/database/database.dart)

### 4.1.3 DAO 层

- [x] `ProjectDao`: create, getAll, getById, update, delete
- [x] `MessageDao`: insert, getByChatId, getLastN, deleteByChatId
- [x] `ChatDao`: create, getAll, getById, getByProjectId, updateTitle, updateSummary, delete

**文件**: [lib/database/daos/project_dao.dart](file:///d:/Repos/LLM/lib/database/daos/project_dao.dart)、[message_dao.dart](file:///d:/Repos/LLM/lib/database/daos/message_dao.dart)、[chat_dao.dart](file:///d:/Repos/LLM/lib/database/daos/chat_dao.dart)

---

## 4.2 Repository 层

### 4.2.1 ChatRepository

- [x] `createChat()` — 创建新 Chat（关联 Project 或独立）
- [x] `getChat(id)` / `getChatsByProject(projectId)` — 查询 Chat
- [x] `updateChatTitle(id, title)` — 更新标题
- [x] `updateChatSummary(id, summary)` — 更新摘要
- [x] `saveUserMessage(chatId, content)` — 保存用户消息
- [x] `saveAssistantMessage(chatId, content)` — 保存 AI 消息
- [x] `getHistory(chatId)` — 获取历史消息
- [x] `generateTitle(firstMessage)` — 自动生成 Chat 标题（调用 LLM）
- [x] `buildContext(project, history, userMessage)` — 组装 LLM 上下文

**上下文组装策略（5 层）**:
1. System Prompt（Project 级别角色设定）
2. Project Summary（跨 Chat 全局摘要）
3. Chat Summary（当前会话增量摘要）
4. 参考文档（按需注入）
5. 最近历史消息 + 当前提问

**文件**: [lib/data/repositories/chat_repository/chat_crud.dart](file:///d:/Repos/LLM/lib/data/repositories/chat_repository/chat_crud.dart)、[chat_stream.dart](file:///d:/Repos/LLM/lib/data/repositories/chat_repository/chat_stream.dart)、[chat_summary.dart](file:///d:/Repos/LLM/lib/data/repositories/chat_repository/chat_summary.dart)

### 4.2.2 ProjectRepository

- [x] `create(input)` — 创建 Project
- [x] `getAll()` — 获取所有 Project
- [x] `getById(id)` — 获取单个 Project
- [x] `update(id, {...})` — 更新 Project
- [x] `delete(id)` — 删除 Project（级联删除关联 Chat 和 Message）

**文件**: [lib/data/repositories/project_repository.dart](file:///d:/Repos/LLM/lib/data/repositories/project_repository.dart)

---

## 4.3 领域模型

### 4.3.1 Project

```dart
class Project {
  final String id;          // UUID v4
  final String name;
  final String systemPrompt;
  final String summary;     // 项目全局摘要
  final String model;
  final double temperature;
  final List<String> documents;
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

### 4.3.2 Chat（v2 迁移新增）

```dart
class Chat {
  final String id;          // UUID v4
  final String? projectId;  // 关联 Project（可为空，独立对话）
  final String title;       // 对话标题（自动生成）
  final String summary;     // 当前会话增量摘要
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

**文件**: [lib/domain/models/chat.dart](file:///d:/Repos/LLM/lib/domain/models/chat.dart)

### 4.3.3 ChatMessage

```dart
enum MessageRole { user, assistant }

class ChatMessage {
  final String id;
  final String chatId;      // 关联 Chat（v4 迁移后）
  final MessageRole role;
  final String content;
  final DateTime timestamp;
  final String? audioPath;
}
```

---

## 4.4 UI 层

### 4.4.1 ProjectListScreen

- [x] ListView 展示所有 Project
- [x] 每个 Project 显示名称、system prompt
- [x] 右键菜单：设置（进入详情页）/ 删除
- [x] 点击进入对话
- [x] PopScope 返回键导航到聊天页

### 4.4.2 ProjectDetailScreen

- [x] 名称输入（必填）
- [x] System Prompt 输入（多行文本，可选）
- [x] 文档上传（file_picker）
- [x] 文档列表（查看/删除）
- [x] 保存按钮

### 4.4.3 Chat 列表与切换

- [x] Drawer 中显示"当前对话"和 Projects 列表
- [x] 聊天记录区域（最近对话 + 最近 Projects，数量受限）
- [x] 切换时加载对应聊天记录
- [x] 无 Project 时可聊天（默认独立 Chat）
- [x] 对话模式下自动创建新 Chat（如当前无 Chat）
- [x] 首条消息自动生成 Chat 标题

---

## 4.5 消息与 Project/Chat 关联

- [x] 发送消息时自动关联当前 Chat ID
- [x] 切换 Chat 时保存当前对话状态
- [x] 每个 Chat 独立维护上下文（历史消息）
- [x] 无 Chat 时自动创建（对话模式 / 首次发送）
- [x] Project 删除时级联删除关联 Chat 和 Message

---

## 完成标志

✅ 无需创建 Project 即可聊天 → 创建"小说创作"Project → 填入 System Prompt → 上传文档 → 切换对话 → AI 按角色回答 → 自动生成 Chat 标题 → 查看历史 Chat 列表

---

## 常见问题

| 问题 | 解决 |
|------|------|
| drift 代码生成失败 | 确保 `build_runner` 和 `drift_dev` 版本匹配 |
| 数据库迁移报错 | 使用 `MigrationStrategy.onUpgrade` 处理版本升级，注意异常捕获 |
| Project 切换后消息错乱 | 检查 Provider 是否正确刷新状态 |
| 删除 Project 后消息残留 | 确保外键约束设置 `ON DELETE CASCADE` |
| Chat 标题生成失败 | 检查 LLM API Key 是否配置 |
