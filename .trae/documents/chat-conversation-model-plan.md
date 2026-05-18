# Chat（对话）数据模型重构计划

## 问题说明

当前代码中：
- `Messages` 通过 `project_id` 直接关联 `Projects`
- 没有独立的"对话（Chat）"实体
- "新对话"（clearCurrentProject）误当作创建 Project

## 目标数据模型

```
Project (工作空间/知识库)
  ├── id, name, systemPrompt, model, temperature, documents, ...
  ├── Chat 1 (对话1)
  │     ├── id, title (自动生成)
  │     └── Messages...
  ├── Chat 2 (对话2)
  │     └── Messages...
  └── ...

独立对话 (不受 Project 管理)
  └── Chat (standalone)
        ├── id, title (自动生成), projectId = null
        └── Messages...
```

## 实现步骤

### Step 1: 新增 `Chats` 数据库表

**文件**: `lib/database/tables.dart`

```dart
@DataClassName('ChatRow')
class Chats extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().named('project_id').nullable()();  // 可选关联 Project
  TextColumn get title => text()();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();

  @override
  Set<Column> get primaryKey => {id};
}
```

修改 `Messages` 表：
- 将 `project_id` 改为 `chat_id`（非空，FK → Chats.id）
- 保持其他字段不变

### Step 2: 新增 `Chat` 领域模型

**文件**: `lib/domain/models/chat.dart` (新建)

```dart
class Chat {
  final String id;
  final String? projectId;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;

  // constructor + copyWith
}
```

### Step 3: 修改 `ChatMessage` 模型

**文件**: `lib/domain/models/message.dart`

- 将 `projectId` → `chatId`
- 更新 `toLLMMessage()` 不受影响，`buildContextMessages` 不受影响

### Step 4: 新增 `ChatDao`

**文件**: `lib/database/daos/chat_dao.dart` (新建)

方法：
- `create({String? projectId, String title})` → `Chat`
- `getByProjectId(String projectId)` → `List<Chat>`
- `getAll()` → `List<Chat>` (所有 standalone chats)
- `getById(String id)` → `Chat?`
- `updateTitle(String id, String title)` → `void`
- `delete(String id)` → `void` (级联删除关联的 Messages)

### Step 5: 修改 `MessageDao`

**文件**: `lib/database/daos/message_dao.dart`

- 所有 `projectId` 引用 → `chatId`
- `getByProjectId` → `getByChatId`
- `deleteByProjectId` → `deleteByChatId`
- `getLastN` 参数改名为 `chatId`

### Step 6: 修改 `ProjectDao`

**文件**: `lib/database/daos/project_dao.dart`

- 新增 `deleteCascade(String id)` 方法：删除 Project 时级联删除关联的 Chats 和 Messages
- 原有 `delete` 不变

### Step 7: 数据库迁移

**文件**: `lib/database/database.dart`

- schemaVersion: 1 → 2
- `onUpgrade` 迁移逻辑：
  1. 创建 `chats` 表
  2. 遍历已有 `projects`，为每个项目创建 1 个默认 Chat（title = "对话 1"）
  3. 遍历已有 `messages`，将 `project_id` 的值迁移到对应 Chat 的 `chat_id`
  4. 添加 `chat_id` 列到 `messages` 表，将数据从 `project_id` 复制到 `chat_id`
  5. （可选）删除 `project_id` 列
- 注册 `ChatDao` 到 `AppDatabase`

### Step 8: 修改 `ChatRepository`

**文件**: `lib/data/repositories/chat_repository.dart`

- 注入 `ChatDao` 和 `MessageDao`
- `saveUserMessage` / `saveAssistantMessage` → 使用 `chatId` 而非 `projectId`
- `chatStream` / `buildContext` → 接收 `Chat` 而非 `Project`，从 Chat 获取 projectId 来查找 system prompt
- `generateTitle` 保持不变

### Step 9: 修改 `ProjectRepository`

**文件**: `lib/data/repositories/project_repository.dart`

- 注入 `ChatDao`
- `delete(String id)` → 先级联删除关联 Chats 再删 Project

### Step 10: 重构 `ChatProvider`

**文件**: `lib/providers/chat_provider.dart`

新增状态：
```dart
Chat? _currentChat;         // 当前对话
List<Chat> _chats = [];     // 当前 Project 下的对话列表
```

新增方法：
- `loadChats(String? projectId)` → 加载对话列表
- `createChat({String? projectId})` → 创建新对话，设为当前
- `switchChat(Chat chat)` → 切换对话，加载消息
- `deleteChat(String chatId)` → 删除对话
- `loadMessages()` → 加载当前对话的消息（改自 `loadMessages(String projectId)`）

`sendMessage` 修改：
- 使用 `_currentChat.id` 而非 `effectiveProject.id`
- 标题生成逻辑：首条消息自动更新 `_currentChat.title`

`generateTitle` 修改：
- 生成标题后调用 `ChatDao.updateTitle()` 更新数据库
- 同时更新 `_currentChat.title`，通知 UI

### Step 11: 重构 `ProjectProvider`

**文件**: `lib/providers/project_provider.dart`

- 移除 `_defaultProject` 静态实例（不再需要）
- `effectiveProject` 变为真正从数据库加载的 Project 或者 null
- `clearCurrentProject()` → 只清空当前 Project 选择，不影响 Chat 选择

### Step 12: 更新 `ChatScreen`

**文件**: `lib/screens/chat_screen.dart`

- "新对话" → 调用 `ChatProvider.createChat()`，创建新的对话 session
- AppBar 标题 → 显示当前 Chat 的 title
- AppBar 新增下拉菜单 → 切换当前 Project 下的不同 Chat
- stream 监听器 → 标题生成后更新 UI 中的 title 显示
- `_sendMessage` / `_handleVoiceSend` → 使用 `_currentChat.id` 而非 `projectId`

### Step 13: 更新 `ProjectListScreen`

**文件**: `lib/screens/project_list_screen.dart`

- 点击 Project 展开该 Project 下的所有 Chat 列表
- Chat 条目显示 title（自动生成的标题）
- 点击 Chat 跳转到 ChatScreen 并切换到该对话
- 长按 Chat 可删除

### Step 14: 更新 `main.dart`

**文件**: `lib/main.dart`

- 初始化 `ChatDao`
- 注册到相关 Repository

---

## 最终数据流

```
用户操作 → ChatScreen
  → ChatProvider
      → ChatDao (创建/切换/删除 Chat)
      → MessageDao (保存/加载消息)
      → ChatRepository.generateTitle (LLM 生成标题)
      → ChatRepository.chatStream (LLM 回复)
```

## 文件变更清单

| 操作 | 文件 | 说明 |
|------|------|------|
| 新建 | `lib/domain/models/chat.dart` | Chat 领域模型 |
| 新建 | `lib/database/daos/chat_dao.dart` | Chat DAO |
| 修改 | `lib/database/tables.dart` | 新增 Chats 表，修改 Messages 表的 project_id → chat_id |
| 修改 | `lib/database/database.dart` | 注册 Chats 表，更新 schema version，添加迁移逻辑 |
| 修改 | `lib/domain/models/message.dart` | projectId → chatId |
| 修改 | `lib/database/daos/message_dao.dart` | projectId → chatId |
| 修改 | `lib/database/daos/project_dao.dart` | 新增 deleteCascade |
| 修改 | `lib/data/repositories/chat_repository.dart` | 注入 ChatDao，使用 chatId |
| 修改 | `lib/data/repositories/project_repository.dart` | 注入 ChatDao，级联删除 |
| 修改 | `lib/providers/chat_provider.dart` | 管理 Chat 会话，自动生成标题 |
| 修改 | `lib/providers/project_provider.dart` | 移除 defaultProject 静态实例 |
| 修改 | `lib/screens/chat_screen.dart` | 支持多对话切换，显示标题 |
| 修改 | `lib/screens/project_list_screen.dart` | 显示 Project 下的 Chat 列表 |
| 修改 | `lib/main.dart` | 初始化 ChatDao |