import 'package:flutter/material.dart';

import '../database/database.dart';
import '../injection.dart';
import '../services/memory_service.dart';
import '../widgets/markdown_viewer.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<MemoryRow> _favorites = [];
  bool _loading = true;
  String _searchQuery = '';
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFavorites() async {
    setState(() => _loading = true);
    try {
      final memoryService = getIt<MemoryService>();
      final all = await memoryService.getRecent(null, limit: 100);
      setState(() {
        _favorites = all.where((m) => m.source == 'user_favorite').toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _search() async {
    if (_searchQuery.isEmpty) {
      await _loadFavorites();
      return;
    }
    setState(() => _loading = true);
    try {
      final memoryService = getIt<MemoryService>();
      final results = await memoryService.searchGlobal(_searchQuery);
      setState(() {
        _favorites = results.where((m) => m.source == 'user_favorite').toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _deleteFavorite(String id) async {
    try {
      final memoryService = getIt<MemoryService>();
      await memoryService.forgetById(id);
      await _loadFavorites();
    } catch (_) {}
  }

  Future<void> _exportMarkdown() async {
    final buffer = StringBuffer('# 收藏夹\n\n');
    for (final f in _favorites) {
      buffer.writeln('## ${f.type}');
      buffer.writeln(f.content);
      if (f.keywords != null) buffer.writeln('关键词：${f.keywords}');
      buffer.writeln();
    }
    _showExportDialog(buffer.toString());
  }

  void _showExportDialog(String markdown) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: const Text('导出 Markdown'),
          ),
          body: MarkdownViewer(data: markdown),
        ),
      ),
    );
  }

  void _showFavoriteDetail(MemoryRow fav) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _FavoriteDetailPage(
          fav: fav,
          onDelete: () async {
            await _deleteFavorite(fav.id);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('收藏夹'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_outlined),
            tooltip: '导出 Markdown',
            onPressed: _exportMarkdown,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: '搜索收藏...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                          _loadFavorites();
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (value) => setState(() => _searchQuery = value),
              onSubmitted: (_) => _search(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _favorites.isEmpty
                    ? Center(
                        child: Text(
                          '暂无收藏',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.5),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        itemCount: _favorites.length,
                        itemBuilder: (context, index) {
                          final fav = _favorites[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8.0),
                            child: ListTile(
                              leading: Icon(
                                Icons.star,
                                color: theme.colorScheme.primary,
                              ),
                              title: Text(
                                fav.content,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: fav.keywords != null
                                  ? Text(
                                      fav.keywords!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.5),
                                      ),
                                    )
                                  : null,
                              trailing: IconButton(
                                icon: Icon(
                                  Icons.delete_outline,
                                  color: theme.colorScheme.error,
                                ),
                                onPressed: () => _deleteFavorite(fav.id),
                              ),
                              onTap: () => _showFavoriteDetail(fav),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _FavoriteDetailPage extends StatelessWidget {
  final MemoryRow fav;
  final VoidCallback onDelete;

  const _FavoriteDetailPage({required this.fav, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mdContent = StringBuffer();
    mdContent.writeln(fav.content);
    if (fav.keywords != null && fav.keywords!.isNotEmpty) {
      mdContent.writeln();
      mdContent.writeln('---');
      mdContent.writeln();
      mdContent.writeln('**关键词**：${fav.keywords}');
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('收藏详情'),
        actions: [
          IconButton(
            icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
            tooltip: '删除',
            onPressed: () {
              onDelete();
              Navigator.pop(context);
            },
          ),
        ],
      ),
      body: MarkdownViewer(data: mdContent.toString()),
    );
  }
}
