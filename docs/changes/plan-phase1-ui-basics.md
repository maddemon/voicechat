# Phase 1：基础 UI 修复

**依赖**：无
**涉及问题**：问题3（AppBar 标题居中 + +按钮）、问题5（设置页返回按钮）

---

## 3. AppBar 标题居中 + 右侧 + 按钮

### 现状
标题显示 project 名称（左对齐），leading 菜单按钮，actions 仅含停止生成按钮。

### 改动文件
`lib/screens/chat_screen.dart`

### 具体实现
- `title`：改为 `const Text('对话')`
- `centerTitle: true`
- `actions`：
  - 新增 `IconButton(icon: Icons.add)` → 点击弹出 `showModalBottomSheet`，包含两个选项：
    - "新对话" → 调用 `ProjectProvider.clearCurrentProject()` + 清空消息列表 + `_chatController.setMessages([])`
    - "新主题" → 调用 `_showCreateProjectDialog(context)`（将 `app.dart` 中该函数改为非私有或移到公用位置）
  - 保留流式时的停止按钮

```dart
// AppBar 修改示意
AppBar(
  leading: IconButton(
    icon: const Icon(Icons.menu),
    onPressed: () => scaffoldKey.currentState?.openDrawer(),
  ),
  title: const Text('对话'),
  centerTitle: true,
  actions: [
    if (_isStreaming)
      IconButton(
        icon: const Icon(Icons.stop),
        onPressed: () => context.read<ChatProvider>().cancelStreaming(),
        tooltip: '停止生成',
      ),
    IconButton(
      icon: const Icon(Icons.add),
      onPressed: _showNewChatOptions,
      tooltip: '新对话',
    ),
  ],
)
```

### 验证
- 首页顶部居中显示"对话"
- 右侧 + 按钮点击弹出菜单（新对话、新主题）
- 流式生成时停止按钮正常显示

---

## 5. 设置页左侧改为返回按钮

### 现状
设置页在 `ShellRoute` 内，leading 是菜单按钮打开侧边栏。

### 改动文件
`lib/screens/settings_screen.dart`

### 具体实现
- 将 `AppBar.leading` 从 `Icons.menu`（侧边栏）改为 `Icons.arrow_back`（返回）
- 点击调用 `context.go('/chat')`
- 移除 `PopScope` 包裹（不再需要拦截返回键）

```dart
// 改动前
leading: IconButton(
  icon: const Icon(Icons.menu),
  onPressed: () => scaffoldKey.currentState?.openDrawer(),
),

// 改动后
leading: IconButton(
  icon: const Icon(Icons.arrow_back),
  onPressed: () => context.go('/chat'),
),
```

### 验证
- 进入设置页 → 左侧显示返回箭头
- 点击 → 返回聊天首页