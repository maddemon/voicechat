# 侧边栏搜索改造计划

## 目标

1. **侧边栏动画优化**：仿 DeepSeek 侧边栏滑入/滑出时的微缩放效果（滑入时从 0.97→1.0，滑出时从 1.0→0.97）
2. **左侧栏改造**：移除 logo/名称/主题列表，改为纯聊天记录搜索栏，搜索**当前项目的全部**聊天记录（按 title/summary 过滤）
3. **右侧栏改造**：移除关闭按钮，AppBar 标题改为搜索框，文档列表可搜索过滤（按 filename/summary 过滤）

***

## 搜索效率方案

Chat 和 Document 元数据都存储在 SQLite（Drift），所以搜索都走 DAO 层的 SQL `LIKE` 过滤：

| 数据   | 存储位置                      | 搜索方式                                                                          | 效率        |
| ---- | ------------------------- | ----------------------------------------------------------------------------- | --------- |
| 聊天记录 | `Chats` 表（SQLite）         | ChatDao 新增 `searchByProjectId()`，SQL `LIKE` 匹配 `title` + `summary`            | 高（数据库级过滤） |
| 文档   | `DocumentMetas` 表（SQLite） | DocumentMetaDao 新增 `searchByProjectId()`，SQL `LIKE` 匹配 `filename` + `summary` | 高（数据库级过滤） |

两种搜索都满足当前需求（单个项目的数据量通常 ≤ 几百条），不需要引入外部搜索引擎。

***

## 步骤

### Step 1: DualSidebarScaffold 缩放动画

**文件**: `lib/widgets/dual_sidebar_scaffold.dart`

**改动**:

* 在左右侧边栏的 `AnimatedBuilder` 中嵌套 `Transform.scale`：

  * 左侧栏：`scaleX = 0.97 + 0.03 * _leftController.value`，`alignment: Alignment.centerRight`

  * 右侧栏：`scaleX = 0.97 + 0.03 * _rightController.value`，`alignment: Alignment.centerLeft`

* `Transform.scale` 包裹在 `Transform.translate` **外部**和 `Positioned` **内部**

**效果**: 滑入时从 97% 宽平滑展开到 100%，滑出时从 100% 收缩到 97%，像"向前展开 / 向后退缩"

### Step 2: ChatDao 新增搜索方法

**文件**: `lib/database/daos/chat_dao.dart`

**改动**: 新增 `searchByProjectId(String projectId, String query)` 方法

```dart
Future<List<Chat>> searchByProjectId(String projectId, String query) async {
  final pattern = '%$query%';
  final rows = await (_db.select(_db.chats)
        ..where((t) =>
            t.projectId.equals(projectId) &
            (t.title.like(pattern) | t.summary.like(pattern)))
        ..orderBy([
          (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)
        ]))
      .get();
  return rows.map(_toDomain).toList();
}
```

**验证**: SQLite 层面直接过滤，仅返回匹配行，无需加载全部数据到内存。

### Step 3: ChatRepository 透传搜索方法

**文件**: `lib/data/repositories/chat_repository/chat_crud.dart` + `lib/data/repositories/chat_repository.dart`

**改动**:

* `ChatCrudMixin` 新增 `searchChats(String projectId, String query)` → 调 `_chatDao.searchByProjectId`

* `ChatRepository` 新增 `searchChats(String projectId, String query)` → 透传

### Step 4: ChatProvider 新增搜索能力

**文件**: `lib/providers/chat_provider/chat_messages_mixin.dart`

**改动**: 新增 `searchChats(String projectId, String query)` 方法 → 调 `_repository.searchChats`，返回 `List<Chat>`

### Step 5: DocumentMetaDao 新增搜索方法

**文件**: `lib/database/daos/document_meta_dao.dart`

**改动**: 新增 `searchByProjectId(String projectId, String query)` 方法

```dart
Future<List<DocumentMetaRow>> searchByProjectId(
    String projectId, String query) async {
  final pattern = '%$query%';
  return await (_db.select(_db.documentMetas)
        ..where((t) =>
            t.projectId.equals(projectId) &
            (t.filename.like(pattern) | t.summary.like(pattern)))
        ..orderBy([
          (t) => OrderingTerm(
              expression: t.lastModified, mode: OrderingMode.desc)
        ]))
      .get();
}
```

### Step 6: 左侧栏 → 纯聊天记录搜索

**文件**: `lib/widgets/app_drawer.dart`

**改动**:

* 完全重写为搜索页面

* 顶部搜索框（hint: "搜索聊天记录..."）

* 搜索框下方：

  * 搜索框为**空**时：显示"搜索聊天记录"提示文字

  * 搜索框有**内容**时：调用 `ChatProvider.searchChats(currentProject.id, query)` 加载匹配的聊天记录

* **移除**：logo/名称区域、主题列表、分隔线、聊天记录标题 —— 所有非搜索部分全部移除

* **保留**：底部"设置"按钮

**交互**:

* 输入用 `debounce`（300ms）避免频繁查库

* 搜索结果项 → 点击切换聊天 → 关闭侧边栏

* 每项显示：聊天标题 + 更新时间

### Step 7: 右侧栏 → 文档搜索

**文件**: `lib/widgets/document_drawer.dart`
**配套文件**: `lib/database/daos/document_meta_dao.dart`

**DocumentMetaDao 改动**:

* 新增 `searchByProjectId(String projectId, String query)` 方法

* 用 SQL `LIKE` 匹配 `filename` + `summary`

* 按 `lastModified` 降序排列

**DocumentDrawer 改动**:

* AppBar 保持不变，但：

  * **移除**关闭按钮（`IconButton(icon: Icons.close)`）

  * **标题**改为 `TextField` 搜索框（hint: "搜索文档..."），初始内容或为空时显示占位文字

* 搜索框下方文档列表：

  * 搜索框为空时：加载并显示全部文档（通过 `DocumentService.listDocuments()`）

  * 搜索框有内容时：调用 `DocumentMetaDao.searchByProjectId()` 匹配 filename/summary

* 保留文档的打开、版本历史、删除功能

### Step 8: 验证

* `dart format .`

* `flutter analyze`

* `flutter test`

