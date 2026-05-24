# 侧边栏改造方案（v3）

## 目标
将当前左右双侧边栏合并为统一的单侧边栏，新增主题列表入口、全文搜索、Segment 切换、长按菜单、聊天气泡文档变更展示等功能。

---

## 分步实施计划

### 前置步骤 A：DocumentChanges 持久化（Kimi 方案直接采用）

> 这是聊天气泡中文档变更展示的前置依赖。当前 `ChatMessage.documentChanges` 仅在 domain 模型存在，从未入库，消息重载后丢失。

**改动内容（完全按 Kimi 的方案）：**

A1. `lib/services/tool_executor.dart` — `ToolExecutionResult` 增加 `documentChange` 字段；`_updateDocument` 从 `DiffResult` 构造 `DocumentChange`；`execute()` 特殊处理 `update_document`

A2. `lib/data/repositories/chat_repository/chat_stream.dart` — `ChatToolCallCompletedEvent` 增加 `documentChange` 字段；`chatStreamWithTools` 传递

A3. `lib/providers/chat_provider/chat_streaming_mixin.dart` — 增加 `_documentChanges` 收集器；修改 `onToolCallCompleted`

A4. `lib/providers/chat_provider/chat_messages_mixin.dart` — 事件处理传递 `documentChange`；`onDone` 收集并持久化

A5. `lib/data/repositories/chat_repository.dart` — `saveAssistantMessage` 增加 `documentChanges` 参数

A6. `lib/data/repositories/chat_repository/chat_crud.dart` — `saveAssistantMessage` 增加 `documentChanges` 参数并传递给 `ChatMessage` 构造函数

A7. `lib/database/tables.dart` — Messages 表新增 `document_changes_json` 列（Text, nullable）

A8. `lib/database/daos/message_dao.dart` — `insert()` 序列化 `documentChanges` 为 JSON 存入；`_toDomain()` 从 JSON 反序列化还原

A9. `lib/database/database.dart` — `schemaVersion` 升到 7；`onUpgrade` 添加 `ALTER TABLE messages ADD COLUMN document_changes_json TEXT`

---

### 步骤 1：数据层 — 全文搜索支持

**1.1 `MessageDao` 新增 `searchMessagesByKeyword`**
- 跨表 JOIN：`messages` + `chats`
- 根据 `projectId` 找到该项目的所有聊天 → 在这些聊天的消息内容中模糊匹配关键字
- **返回类型**：定义新数据结构 `MessageSearchResult`：
  ```dart
  class MessageSearchResult {
    final String chatId;
    final String chatTitle;
    final String messageContent;   // 匹配到的消息正文
    final int matchPosition;       // 关键字在 content 中的位置
  }
  ```

**1.2 `ChatRepository` 新增 `searchMessagesByContent`** — 封装 DAO 调用

**1.3 `ChatProvider` 新增 `searchMessages`** — View 层入口

**1.4 `DocumentService` 新增 `searchDocumentsByContent`**
- 遍历项目文档目录逐个读取 .md 文件，字符串匹配关键字
- **异步隔离**：使用 `Isolate` 或 `compute` 执行文件搜索，避免卡 UI
- 返回：`(filename, matchedLine, matchPosition)`

---

### 步骤 2：新页面 — 搜索页 `SearchScreen`

- 路由：`/search`
- **布局**：全屏页面，也在 `ShellRoute` 中，被 `DualSidebarScaffold` 包裹。打开前自动关闭侧边栏。
- 顶部搜索框，带 300ms 防抖，带清空按钮
- 搜索结果分两区展示：聊天结果、文档结果
- 聊天结果：显示聊天标题 + 匹配关键字的消息片段（前后一句话），**关键字高亮**
- 文档结果：显示文档名称（无 .md）+ 匹配关键字的一句话，**关键字高亮**
- 点击聊天结果 → 切换到该聊天并跳转 `/chat`
- 点击文档结果 → 用提取后的 `DocumentViewerScreen` 打开文档
- 搜索无结果 → 显示"未找到匹配结果"
- 离开页面时清空搜索状态

---

### 步骤 3：统一侧边栏组件 `AppSidebar`

替换 `AppDrawer` 和 `DocumentDrawer`，新建 `lib/widgets/app_sidebar.dart`：

```
┌─────────────────────┐
│  🧡 心旅             │  ← 固定
├─────────────────────┤
│  📋 所有主题          │  ← 固定，点击→/projects
│  🔍 搜索              │  ← 固定，点击→/search
├─────────────────────┤
│  [聊天] [文档]        │  ← 固定，Segment 切换（默认聊天，状态保持）
├─────────────────────┤
│  今天                 │      ↓ 列表区域可滚动
│  ├ 项目需求讨论        │
│  ├ API设计方案         │
│  7天内                │
│  ├ ...                │
│  或                   │
│  architecture         │
│  api-spec             │
│  ...                  │
├─────────────────────┤
│  ⚙️ 设置              │  ← 底部固定
└─────────────────────┘
```

**布局规则：** Logo、按钮区、Segment 固定不滚动，仅列表区域可滚动。宽度保持 280dp。

**"所有主题"按钮：** 点击 → 导航到 `/projects`（已有 `ProjectListScreen`，标题"主题"）。在该页面可查看所有主题、切换主题、右上角新建主题。

**Segment 切换：** 默认选中"聊天"。切换状态在侧边栏关闭再打开时保持。聊天数据来自 `ChatProvider.chats`（当前项目），文档数据来自 `DocumentService.listDocuments`（当前项目）。

**聊天记录列表：**
- 按时间分组：今天 / 7天内 / 30天内 / YYYY年M月
- 只显示标题，不显示相对时间
- 不分页，全部显示
- 点击 → 切换到该聊天
- 长按菜单：修改标题 | 删除

**文档记录列表：**
- 显示文件名，去掉 `.md` 后缀
- 不分页，全部显示
- 点击 → 用提取后的 `DocumentViewerScreen` 打开文档
- 长按菜单：修改名称 | 删除 | 历史版本
- 菜单框架支持后续扩展新选项（分享、编辑等）

**TODO：自动滚动定位到当前聊天并高亮**（后续实现）

**关于 `ChatBubble`：** 现有的 `ChatBubble`（`lib/widgets/chat_bubble.dart`）不再使用，文档变更展示在 `chat_message_list.dart` 的 `textMessageBuilder` 中实现。

---

### 步骤 4：提取 `_DocumentViewer` 为独立组件

当前 `document_drawer.dart` 内部定义了私有 `_DocumentViewer`，包含文档查看/编辑/预览/保存功能。

**操作：** 提取为 `lib/screens/document_viewer_screen.dart`，作为独立的路由页面。

**用途：**
- 步骤 2 搜索页点击文档结果需要打开
- 步骤 6 聊天气泡"打开文档"按钮需要打开
- 后续替换 `DocumentDrawer` 中的内嵌调用

---

### 步骤 5：补充缺失的 Service/Provider 方法

**5.1 文档重命名**
- `DocumentService` 新增 `renameDocument(projectId, oldFilename, newFilename)`：
  - 读取旧文件内容，写入新文件，删除旧文件
  - 调用 `_saveSnapshot` 记录版本历史
  - 更新 `DocumentMetaDao` 中的记录
  - 触发 `onDocumentChanged` 回调

**5.2 聊天标题修改**
- `ChatProvider` 已有 `updateChatTitle(chatId, title)`？查代码发现 `ChatRepository` 有 `updateChatTitle`，但 `ChatProvider` 没有暴露给 View 层的方法
- 新增 `ChatProvider.updateChatTitle(chatId, title)` 封装 `repository.updateChatTitle`

**5.3 文档名称修改校验**
- 新名称不允许为空或纯空格
- 新名称不能与已有文档重名
- 提示：如果输入不带 `.md` 后缀，自动补全

---

### 步骤 6：集成到主框架

**6.1 修改 `DualSidebarScaffold` 支持单侧边栏模式**
- 新增参数 `enableRightSidebar`（默认 true）
- 当 `enableRightSidebar = false` 时：
  - 不渲染右侧侧边栏图层
  - **屏蔽右侧滑动手势**，只监听左侧滑出
  - 简化 `_onHorizontalDragUpdate` 逻辑

**6.2 更新 `app.dart`**
- `rightSidebar` 传 `const SizedBox.shrink()`
- `DualSidebarScaffold` 设 `enableRightSidebar: false`
- 新增路由 `/search` → `SearchScreen`

**6.3 更新 `ChatAppBar`**
- 菜单按钮 → 打开新的统一侧边栏
- 移除 `focusDocument` 标签（功能迁移到步骤 7）
- 保留蓝牙、新聊天、停止等按钮

**6.4 `focusDocument` 的处理**
- `ChatProvider.focusDocument` 状态管理**保留**
- UI 展示：从 `ChatAppBar` 移到聊天气泡的文档变更卡片中
- 当用户点击聊天气泡中的文档变更 ActionChip → "打开文档"时，自动设为 `focusDocument`
- 用户可在 `/projects` 页面手动设置 `focusDocument`

---

### 步骤 7：聊天气泡中文档变更展示

- 数据已通过前置步骤 A 持久化，`ChatMessage.documentChanges` 可用
- 在 `chat_message_list.dart` 的 `textMessageBuilder` 中实现
- 检测 `message.documentChanges.isNotEmpty`
- 用 `ActionChip` 展示每个变更：`📄 filename (+N -N)`
- 点击 ActionChip → 弹窗：文件名 + `diffSummary`
- 弹窗按钮：「打开文档」→ `DocumentViewerScreen`；「查看完整 diff」→ diff 视图
- 支持同一条消息有多个文档变更

---

### 步骤 8（可选）：清理

- 删除 `DocumentDrawer`
- `AppDrawer` 保留供参考，待后续清理
- `DualSidebarScaffold` 清理右侧相关逻辑（conditionally）
- `ChatBubble` 如果不再使用，移除

---

## 路由规划

| 路由 | 页面 | 说明 |
|------|------|------|
| `/chat` | `ChatScreen` | 主聊天界面（不变） |
| `/chats` | `ChatListScreen` | 旧聊天列表，保留但不从侧边栏进入 |
| `/projects` | `ProjectListScreen` | **主题列表页（已有）** |
| `/search` | `SearchScreen` | **新：全文搜索（ShellRoute 内）** |
| `/settings` | `SettingsScreen` | 设置（不变） |
| `/document-viewer` | `DocumentViewerScreen` | **新：独立文档查看/编辑页（提取自 _DocumentViewer）** |

---

## 完整文件变更清单

| 文件 | 操作 | 说明 |
|------|------|------|
| **前置：DocumentChanges 持久化** | | |
| `lib/services/tool_executor.dart` | 修改 | ToolExecutionResult + documentChange；_updateDocument 返回 ToolExecutionResult |
| `lib/data/repositories/chat_repository/chat_stream.dart` | 修改 | ChatToolCallCompletedEvent + documentChange；传递 |
| `lib/providers/chat_provider/chat_streaming_mixin.dart` | 修改 | _documentChanges 收集器；onToolCallCompleted |
| `lib/providers/chat_provider/chat_messages_mixin.dart` | 修改 | 事件传递；onDone 收集 |
| `lib/data/repositories/chat_repository.dart` | 修改 | saveAssistantMessage + documentChanges 参数 |
| `lib/data/repositories/chat_repository/chat_crud.dart` | 修改 | saveAssistantMessage + documentChanges 参数 |
| `lib/database/tables.dart` | 修改 | Messages 表 + document_changes_json 列 |
| `lib/database/daos/message_dao.dart` | 修改 | insert/_toDomain 处理 documentChangesJson |
| `lib/database/database.dart` | 修改 | schemaVersion 7 + migration |
| **步骤 1：搜索数据层** | | |
| `lib/database/daos/message_dao.dart` | 修改 | + searchMessagesByKeyword（跨表 JOIN） |
| `lib/services/document_service.dart` | 修改 | + searchDocumentsByContent（异步隔离） |
| `lib/data/repositories/chat_repository.dart` | 修改 | + searchMessagesByContent |
| `lib/providers/chat_provider.dart` | 修改 | + searchMessages |
| **步骤 2：搜索页** | | |
| `lib/screens/search_screen.dart` | **新建** | 全文搜索页 |
| **步骤 3：统一侧边栏** | | |
| `lib/widgets/app_sidebar.dart` | **新建** | 统一侧边栏，替换 AppDrawer + DocumentDrawer |
| **步骤 4：文档查看器提取** | | |
| `lib/screens/document_viewer_screen.dart` | **新建** | 从 _DocumentViewer 提取为独立组件 |
| **步骤 5：补充方法** | | |
| `lib/services/document_service.dart` | 修改 | + renameDocument |
| `lib/providers/chat_provider.dart` | 修改 | + updateChatTitle |
| **步骤 6：集成** | | |
| `lib/widgets/dual_sidebar_scaffold.dart` | 修改 | + enableRightSidebar 参数，屏蔽右侧手势 |
| `lib/app.dart` | 修改 | 新路由 + 单侧边栏配置 |
| `lib/app_scaffold.dart` | 修改 | 适配单侧边栏 |
| `lib/screens/chat/chat_app_bar.dart` | 修改 | 简化侧边栏按钮，移除 focusDocument |
| `lib/screens/chat/chat_message_list.dart` | 修改 | 展示文档变更卡片（ActionChip） |
| **步骤 8：清理** | | |
| `lib/widgets/chat_bubble.dart` | 删除/保留 | 确认不再使用后移除 |
| `lib/widgets/document_drawer.dart` | 删除 | 功能已被替代 |