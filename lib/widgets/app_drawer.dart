import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_scaffold.dart';
import '../domain/models/chat.dart';
import '../providers/chat_provider.dart';
import '../providers/navigation_stack_provider.dart';
import '../providers/project_provider.dart';
import '../utils/time_formatter.dart';

class AppDrawer extends StatefulWidget {
  const AppDrawer({super.key});

  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends State<AppDrawer> {
  final TextEditingController _searchController = TextEditingController();
  List<Chat> _searchResults = [];
  List<Chat> _allChats = [];
  Timer? _debounce;
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAllChats());
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _loadAllChats() {
    final chatProvider = context.read<ChatProvider>();
    final projectProvider = context.read<ProjectProvider>();
    chatProvider.loadChats(projectProvider.currentProject.id).then((_) {
      if (mounted) {
        setState(() {
          _allChats = List.from(chatProvider.chats);
        });
      }
    });
  }

  String _timeGroupKey(DateTime dt) {
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return '今天';
    }
    final diff = now.difference(dt);
    if (diff.inDays <= 7) return '7天内';
    if (diff.inDays <= 30) return '30天内';
    return '${dt.year}年${dt.month}月';
  }

  Map<String, List<Chat>> _groupChats(List<Chat> chats) {
    final grouped = <String, List<Chat>>{};
    for (final chat in chats) {
      final key = _timeGroupKey(chat.updatedAt);
      grouped.putIfAbsent(key, () => []).add(chat);
    }
    final orderedKeys = ['今天', '7天内', '30天内'];
    final sorted = <String, List<Chat>>{};
    for (final key in orderedKeys) {
      if (grouped.containsKey(key)) {
        sorted[key] = grouped[key]!;
      }
    }
    final others = grouped.keys.where((k) => !orderedKeys.contains(k)).toList()
      ..sort((a, b) => b.compareTo(a));
    for (final key in others) {
      sorted[key] = grouped[key]!;
    }
    return sorted;
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final projectProvider = context.read<ProjectProvider>();
      final chatProvider = context.read<ChatProvider>();
      setState(() => _isSearching = true);
      final results = await chatProvider.searchChats(
          projectProvider.currentProject.id, query.trim());
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Drawer(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 24.0, 16.0, 8.0),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: '搜索聊天记录...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
                border: InputBorder.none,
                filled: true,
                fillColor:
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
              ),
            ),
          ),
          Expanded(
            child: _buildBody(colorScheme),
          ),
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
            child: ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('设置'),
              onTap: () {
                context.read<NavigationStackProvider>().navigate('/settings');
                dualSidebarKey.currentState?.closeAll();
                context.go('/settings');
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(ColorScheme colorScheme) {
    if (_isSearching) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_searchController.text.trim().isNotEmpty) {
      if (_searchResults.isEmpty) {
        return Center(
          child: Text(
            '未找到匹配的聊天记录',
            style: TextStyle(
              fontSize: 14,
              color: colorScheme.outline.withValues(alpha: 0.6),
            ),
          ),
        );
      }
      return ListView(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: _searchResults.map((chat) {
          return _buildChatItem(chat, colorScheme);
        }).toList(),
      );
    }

    if (_allChats.isEmpty) {
      return Center(
        child: Text(
          '暂无聊天记录',
          style: TextStyle(
            fontSize: 14,
            color: colorScheme.outline.withValues(alpha: 0.6),
          ),
        ),
      );
    }

    final grouped = _groupChats(_allChats);
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: grouped.entries.expand((entry) {
        return [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              entry.key,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colorScheme.outline,
              ),
            ),
          ),
          ...entry.value.map((chat) => _buildChatItem(chat, colorScheme)),
        ];
      }).toList(),
    );
  }

  Widget _buildChatItem(Chat chat, ColorScheme colorScheme) {
    return ListTile(
      leading: const Icon(Icons.chat),
      title: Text(
        chat.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        formatRelativeTime(chat.updatedAt),
        style: TextStyle(
          fontSize: 12,
          color: colorScheme.outline,
        ),
      ),
      onTap: () async {
        final chatProvider = context.read<ChatProvider>();
        await chatProvider.switchChat(chat);
        if (context.mounted) {
          dualSidebarKey.currentState?.closeAll();
          final navStack = context.read<NavigationStackProvider>();
          navStack.navigate('/chat');
          context.go('/chat');
        }
      },
    );
  }
}
