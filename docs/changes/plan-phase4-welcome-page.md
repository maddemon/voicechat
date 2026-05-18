# Phase 4：首页欢迎页（Start + Recent）

**依赖**：无独立依赖
**涉及问题**：问题1

---

## 1. 首页空白时显示 Start + Recent

### 现状
`chat_screen.dart` 的 `emptyChatListBuilder` 仅显示占位图标 + "开始对话吧"。

### 改动文件
- `lib/screens/chat_screen.dart`（新增 `_WelcomeView` 组件）
- `lib/database/daos/message_dao.dart`（新增 `getRecentChatSummaries` 方法）
- `lib/data/repositories/chat_repository.dart`（新增 `getRecentChats` 方法）
- `lib/providers/chat_provider.dart`（新增 `recentChats` 加载逻辑）

---

## DAO 层：最近聊天摘要查询

### MessageDao 扩展
文件：`lib/database/daos/message_dao.dart`

```dart
/// 获取最近的聊天摘要列表（每个 project 最新一条消息）
Future<List<ChatSummary>> getRecentChatSummaries(int limit) async {
  // SQL: 按 projectId 分组取每条最新消息，按时间倒序
  final rows = await (_db.select(_db.messages)
        ..orderBy([(t) => OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)])
        ..limit(limit * 3)) // 多取一些，然后去重
      .get();

  // 去重：保留每个 projectId 第一条（即最新）
  final seen = <String>{};
  final summaries = <ChatSummary>[];
  for (final row in rows) {
    if (seen.add(row.projectId)) {
      summaries.add(ChatSummary(
        projectId: row.projectId,
        lastMessage: row.content,
        lastTime: row.timestamp,
      ));
      if (summaries.length >= limit) break;
    }
  }
  return summaries;
}
```

新增 `ChatSummary` 模型（放在 `message_dao.dart` 或领域模型层）：

```dart
class ChatSummary {
  final String projectId;
  final String lastMessage;
  final DateTime lastTime;

  ChatSummary({
    required this.projectId,
    required this.lastMessage,
    required this.lastTime,
  });
}
```

---

## Repository 层

### ChatRepository 扩展
文件：`lib/data/repositories/chat_repository.dart`

```dart
Future<List<ChatSummary>> getRecentChats(int limit) async {
  return _messageDao.getRecentChatSummaries(limit);
}
```

---

## WelcomeView 组件

### chat_screen.dart 新增

```dart
Widget _buildWelcomeView() {
  final theme = Theme.of(context);
  final projectProvider = context.watch<ProjectProvider>();
  final recentProjects = projectProvider.projects
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  final recentProjectsLimited = recentProjects.length > 3
      ? recentProjects.sublist(0, 3)
      : recentProjects;

  return SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Start 区域标题 ──
        Text('开始', style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
        )),
        const SizedBox(height: 12),
        _ActionCard(
          icon: Icons.chat_bubble_outline,
          title: '新对话',
          subtitle: '开始一个新的对话',
          onTap: _startNewChat,
        ),
        _ActionCard(
          icon: Icons.folder_open,
          title: '新主题',
          subtitle: '创建一个定制主题',
          onTap: () => _showCreateProjectDialog(context),
        ),
        _ActionCard(
          icon: Icons.settings,
          title: '设置',
          ',
          subtitle: '配置 API 和参数',
          onTap: () => context.go('/settings'),
        ),
        const SizedBox(height: 24),

        // ── Recent 区域 ──
        Text('最近', style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
        )),
        const SizedBox(height: 12),

        // 最近 Project
        if (recentProjectsLimited.isNotEmpty)
          ...recentProjectsLimited.map((project) => _ProjectTile(
            name: project.name,
            subtitle: '主题',
            onTap: () {
              context.read<ProjectProvider>().setCurrentProject(project);
              _loadMessages(project.id);
            },
          )),

        // 最近聊天记录
        _RecentChatList(),
      ],
    ),
  );
}

class _ActionCard extends StatelessWidget {
  // ... ListTile with icon, title, subtitle, onTap
}

class _ProjectTile extends StatelessWidget {
  // ... ListTile with project name
}

class _RecentChatList extends StatefulWidget {
  @override
  State<_RecentChatList> createState() => _RecentChatListState();
}

class _RecentChatListState extends State<_RecentChatList> {
  List<ChatSummary>? _recentChats;

  @override
  void initState() {
    super.initState();
    _loadRecentChats();
  }

  Future<void> _loadRecentChats() async {
    // 通过 ChatProvider 或直接调用 Repository 加载最近聊天
    final chats = await context.read<ChatRepository>().getRecentChats(3);
    if (mounted) setState(() => _recentChats = chats);
  }

  @override
  Widget build(BuildContext context) {
    if (_recentChats == null || _recentChats!.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text('暂无最近的聊天记录',
          style: TextStyle(color: Theme.of(context).colorScheme.outline)),
      );
    }
    return Column(
      children: _recentChats!.map((chat) => ListTile(
        leading: const Icon(Icons.chat),
        title: Text(
          chat.lastMessage.length > 30
              ? '${chat.lastMessage.substring(0, 30)}...'
              : chat.lastMessage,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          _formatTime(chat.lastTime),
          style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
        ),
        onTap: () {
          // 切换到该 chat 所在的 project 并加载消息
          context.read<ProjectProvider>().setCurrentProject(
            Project(id: chat.projectId, name: '对话'),
          );
          _loadMessages(chat.projectId);
        },
      )).toList(),
    );
  }
}
```

---

## 替换 emptyChatListBuilder

在 `chat_screen.dart` 中：
```dart
emptyChatListBuilder: (context) => _buildWelcomeView()
```

---

## 新对话 / 新主题逻辑

```dart
void _startNewChat() {
  final projectProvider = context.read<ProjectProvider>();
  projectProvider.clearCurrentProject();
  setState(() {
    _chatController.setMessages([]);
  });
}

void _showCreateProjectDialog(BuildContext context) {
  // 复用 app.dart 的创建 Project 对话框逻辑
  // 可以将 _showCreateProjectDialog 提取到单独的文件（如 utils/dialogs.dart）
  // 或者在 chat_screen.dart 中复制一份
  ...
}
```

推荐将 `_showCreateProjectDialog` 从 `app.dart` 提取到 `lib/utils/dialogs.dart`，供 `app.dart` 和 `chat_screen.dart` 共同引用。

---

## 验证
- 首次进入首页（无消息）→ 显示 Start（新对话/新主题/设置）+ Recent（最近 Project + 最近的聊天记录）
- 有新对话时 → 正常显示聊天消息列表（不显示欢迎页）
- 点击"新对话" → 清空当前对话
- 点击"新主题" → 弹出创建对话框
- 点击"设置" → 进入设置页