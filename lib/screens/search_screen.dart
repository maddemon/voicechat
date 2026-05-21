import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../database/daos/message_dao.dart';
import '../providers/chat_provider.dart';
import '../providers/navigation_stack_provider.dart';
import '../providers/project_provider.dart';
import '../services/document_service.dart';
import 'package:get_it/get_it.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  List<MessageSearchResult> _chatResults = [];
  List<DocumentSearchResult> _docResults = [];
  bool _isSearching = false;
  bool _hasSearched = false;

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    if (value.length < 2) {
      setState(() {
        _chatResults = [];
        _docResults = [];
        _hasSearched = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _performSearch(value);
    });
  }

  Future<void> _performSearch(String keyword) async {
    setState(() => _isSearching = true);

    try {
      final chatProvider = context.read<ChatProvider>();
      final projectProvider = context.read<ProjectProvider>();
      final documentService = GetIt.instance<DocumentService>();

      final projectId = projectProvider.currentProject.id;

      final chatResults = await chatProvider.searchMessages(
        projectId: projectId,
        keyword: keyword,
      );
      final docResults = await documentService.searchDocumentsByContent(
        projectId: projectId,
        keyword: keyword,
      );

      if (!mounted) return;
      setState(() {
        _chatResults = chatResults;
        _docResults = docResults;
        _isSearching = false;
        _hasSearched = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSearching = false;
        _hasSearched = true;
      });
    }
  }

  Widget _buildHighlightedText(String text, String keyword) {
    if (keyword.isEmpty) return Text(text);
    final lower = text.toLowerCase();
    final kw = keyword.toLowerCase();
    final idx = lower.indexOf(kw);
    if (idx < 0) return Text(text);

    return RichText(
      text: TextSpan(
        children: [
          TextSpan(text: text.substring(0, idx)),
          TextSpan(
            text: text.substring(idx, idx + keyword.length),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          TextSpan(text: text.substring(idx + keyword.length)),
        ],
      ),
    );
  }

  Widget _buildSnippet(String content, String keyword,
      {int contextChars = 40}) {
    final idx = content.toLowerCase().indexOf(keyword.toLowerCase());
    if (idx < 0) return _buildHighlightedText(content, keyword);

    final start = idx > contextChars ? idx - contextChars : 0;
    var end = idx + keyword.length + contextChars;
    if (end > content.length) end = content.length;

    final snippet = content.substring(start, end);
    final prefix = start > 0 ? '...' : '';
    final suffix = end < content.length ? '...' : '';

    return _buildHighlightedText('$prefix$snippet$suffix', keyword);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/chat'),
          ),
          title: TextField(
            controller: _searchController,
            autofocus: true,
            enableSuggestions: false,
            decoration: InputDecoration(
              hintText: '搜索聊天、文档...',
              border: InputBorder.none,
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _chatResults = [];
                          _docResults = [];
                          _hasSearched = false;
                        });
                      },
                    )
                  : null,
            ),
            onChanged: _onSearchChanged,
          ),
        ),
        Expanded(
          child: _buildBody(theme),
        ),
      ],
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_isSearching) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!_hasSearched) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search,
              size: 64,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              '输入关键词搜索聊天和文档',
              style: TextStyle(
                fontSize: 16,
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      );
    }

    if (_chatResults.isEmpty && _docResults.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              size: 64,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              '未找到匹配结果',
              style: TextStyle(
                fontSize: 16,
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_chatResults.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '聊天记录',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ..._chatResults.map((r) => _buildChatResultCard(r, theme)),
          const SizedBox(height: 16),
        ],
        if (_docResults.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '文档',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ..._docResults.map((r) => _buildDocResultCard(r, theme)),
        ],
      ],
    );
  }

  Widget _buildChatResultCard(MessageSearchResult result, ThemeData theme) {
    final keyword = _searchController.text;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.chat),
        title: Text(
          result.chatTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: _buildSnippet(result.messageContent, keyword),
        ),
        onTap: () async {
          final chatProvider = context.read<ChatProvider>();
          final chats = chatProvider.chats;
          final chat = chats.where((c) => c.id == result.chatId).firstOrNull;
          if (chat != null) {
            await chatProvider.switchChat(chat);
            if (context.mounted) {
              final navStack = context.read<NavigationStackProvider>();
              navStack.navigate('/chat');
              context.go('/chat');
            }
          }
        },
      ),
    );
  }

  Widget _buildDocResultCard(DocumentSearchResult result, ThemeData theme) {
    final keyword = _searchController.text;
    final displayName = result.filename.endsWith('.md')
        ? result.filename.substring(0, result.filename.length - 3)
        : result.filename;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.description),
        title: Text(
          displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: _buildSnippet(result.matchedLine, keyword),
        ),
        onTap: () {
          // 打开文档：后续提取 DocumentViewerScreen 后使用
          // context.go('/document-viewer?filename=${result.filename}');
        },
      ),
    );
  }
}
