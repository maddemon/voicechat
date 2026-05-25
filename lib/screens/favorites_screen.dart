import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../database/database.dart';
import '../injection.dart';
import '../providers/project_provider.dart';
import '../services/favorite_service.dart';
import '../widgets/markdown_viewer.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<FavoriteRow> _favorites = [];
  bool _loading = true;
  String _searchQuery = '';
  String? _selectedProjectId;
  final _searchController = TextEditingController();
  List<_ProjectOption> _projects = [];

  @override
  void initState() {
    super.initState();
    _loadProjects();
    _loadFavorites();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _loadProjects() {
    final projectProvider = context.read<ProjectProvider>();
    final projects = projectProvider.projects;
    setState(() {
      _projects = [
        const _ProjectOption(id: null, name: '全部项目'),
        ...projects.map((p) => _ProjectOption(id: p.id, name: p.name)),
      ];
    });
  }

  Future<void> _loadFavorites() async {
    setState(() => _loading = true);
    try {
      final favoriteService = getIt<FavoriteService>();
      List<FavoriteRow> results;
      if (_searchQuery.isNotEmpty) {
        results = await favoriteService.search(_searchQuery);
      } else {
        results = await favoriteService.getByProjectId(
          _selectedProjectId,
          limit: 100,
        );
      }
      if (mounted) {
        setState(() {
          _favorites = results;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deleteFavorite(String id) async {
    try {
      final favoriteService = getIt<FavoriteService>();
      await favoriteService.deleteById(id);
      await _loadFavorites();
    } catch (_) {}
  }

  Future<void> _exportMarkdown() async {
    final buffer = StringBuffer('# 收藏夹\n\n');
    for (final f in _favorites) {
      buffer.writeln('## ${f.summary}');
      buffer.writeln(f.content);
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

  String _truncateContent(String text, {int maxLen = 80}) {
    if (text.length <= maxLen) return text;
    return '${text.substring(0, maxLen)}...';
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
            onPressed: _favorites.isNotEmpty ? _exportMarkdown : null,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    ),
                    onChanged: (value) => setState(() => _searchQuery = value),
                    onSubmitted: (_) => _loadFavorites(),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: DropdownButtonFormField<String>(
              value: _selectedProjectId,
              decoration: InputDecoration(
                labelText: '筛选项目',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              items: _projects.map((p) {
                return DropdownMenuItem(
                  value: p.id,
                  child: Text(p.name, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (value) {
                setState(() => _selectedProjectId = value);
                _loadFavorites();
              },
            ),
          ),
          const SizedBox(height: 8),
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
                                fav.summary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                _truncateContent(fav.content),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                              trailing: IconButton(
                                icon: Icon(Icons.delete_outline,
                                    color: theme.colorScheme.error),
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

  void _showFavoriteDetail(FavoriteRow fav) {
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
}

class _ProjectOption {
  final String? id;
  final String name;

  const _ProjectOption({required this.id, required this.name});
}

class _FavoriteDetailPage extends StatelessWidget {
  final FavoriteRow fav;
  final VoidCallback onDelete;

  const _FavoriteDetailPage({required this.fav, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              fav.summary,
              style: theme.textTheme.titleMedium,
            ),
            if (fav.sourceMessageId != null) ...[
              const SizedBox(height: 8),
              Text(
                '来源消息: ${fav.sourceMessageId}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
            const Divider(height: 24),
            SelectableText(fav.content),
            const SizedBox(height: 16),
            Text(
              '收藏于: ${_formatDateTime(fav.createdAt)}',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
