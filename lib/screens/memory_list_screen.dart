import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../database/database.dart';
import '../domain/models/memory.dart';
import '../injection.dart';
import '../providers/project_provider.dart';
import '../services/memory_service.dart';

class MemoryListScreen extends StatefulWidget {
  const MemoryListScreen({super.key});

  @override
  State<MemoryListScreen> createState() => _MemoryListScreenState();
}

class _MemoryListScreenState extends State<MemoryListScreen> {
  List<MemoryRow> _memories = [];
  bool _loading = true;
  String _searchQuery = '';
  MemoryType? _filterType;
  String? _selectedProjectId;
  final _searchController = TextEditingController();
  List<_ProjectOption> _projects = [];

  @override
  void initState() {
    super.initState();
    _loadProjects();
    _loadMemories();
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

  Future<void> _loadMemories() async {
    setState(() => _loading = true);
    try {
      final memoryService = getIt<MemoryService>();
      var all = await memoryService.getAll();
      all = all.where((m) => m.source != 'user_favorite').toList();

      if (_selectedProjectId != null) {
        all = all.where((m) => m.projectId == _selectedProjectId).toList();
      }

      if (_filterType != null) {
        all = all.where((m) => m.type == _filterType!.name).toList();
      }

      if (_searchQuery.isNotEmpty) {
        final pattern = _searchQuery.toLowerCase();
        all = all
            .where((m) =>
                m.content.toLowerCase().contains(pattern) ||
                (m.keywords?.toLowerCase().contains(pattern) ?? false))
            .toList();
      }
      setState(() {
        _memories = all;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _deleteMemory(String id) async {
    try {
      final memoryService = getIt<MemoryService>();
      await memoryService.forgetById(id);
      await _loadMemories();
    } catch (_) {}
  }

  void _showEditDialog(MemoryRow memory) {
    final controller = TextEditingController(text: memory.content);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑记忆'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: controller,
            maxLines: 8,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '记忆内容',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newContent = controller.text.trim();
              if (newContent.isEmpty) return;
              try {
                final memoryService = getIt<MemoryService>();
                await memoryService.updateContent(memory.id, newContent);
                if (ctx.mounted) Navigator.of(ctx).pop();
                await _loadMemories();
              } catch (_) {}
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _showDetail(MemoryRow memory) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _MemoryDetailPage(
          memory: memory,
          onEdit: () => _showEditDialog(memory),
          onDelete: () async {
            await _deleteMemory(memory.id);
          },
        ),
      ),
    );
  }

  IconData _typeIcon(String typeName) {
    final type = MemoryType.values.where((e) => e.name == typeName).firstOrNull;
    switch (type) {
      case MemoryType.profile:
        return Icons.person;
      case MemoryType.fact:
        return Icons.fact_check_outlined;
      case MemoryType.preference:
        return Icons.tune;
      case MemoryType.summary:
        return Icons.summarize_outlined;
      case MemoryType.insight:
        return Icons.lightbulb_outline;
      default:
        return Icons.memory;
    }
  }

  String _typeLabel(String typeName) {
    final type = MemoryType.values.where((e) => e.name == typeName).firstOrNull;
    switch (type) {
      case MemoryType.profile:
        return '画像';
      case MemoryType.fact:
        return '事实';
      case MemoryType.preference:
        return '偏好';
      case MemoryType.summary:
        return '摘要';
      case MemoryType.insight:
        return '洞察';
      default:
        return typeName;
    }
  }

  String _sourceLabel(String sourceName) {
    switch (sourceName) {
      case 'chat_summary':
        return '对话摘要';
      case 'user_note':
        return '用户笔记';
      case 'document':
        return '文档';
      default:
        return sourceName;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('长期记忆'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 8.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: '搜索记忆...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                          _loadMemories();
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (value) => setState(() => _searchQuery = value),
              onSubmitted: (_) => _loadMemories(),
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
                _loadMemories();
              },
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _buildFilterChip(null, '全部'),
                  const SizedBox(width: 6),
                  for (final type in MemoryType.values) ...[
                    _buildFilterChip(type, _typeLabel(type.name)),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _memories.isEmpty
                    ? Center(
                        child: Text(
                          '暂无记忆',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.5),
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadMemories,
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          itemCount: _memories.length,
                          itemBuilder: (context, index) {
                            final m = _memories[index];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8.0),
                              child: ListTile(
                                leading: Icon(
                                  _typeIcon(m.type),
                                  color: theme.colorScheme.primary,
                                  size: 20,
                                ),
                                title: Text(
                                  m.content,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 4.0),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      _buildInfoChip(
                                        _typeLabel(m.type),
                                        theme.colorScheme.primaryContainer,
                                        theme.colorScheme.onPrimaryContainer,
                                      ),
                                      _buildInfoChip(
                                        _sourceLabel(m.source),
                                        theme.colorScheme.secondaryContainer,
                                        theme.colorScheme.onSecondaryContainer,
                                      ),
                                      _buildInfoChip(
                                        '重要度: ${m.importance.toStringAsFixed(1)}',
                                        theme.colorScheme.tertiaryContainer,
                                        theme.colorScheme.onTertiaryContainer,
                                      ),
                                    ],
                                  ),
                                ),
                                trailing: PopupMenuButton<String>(
                                  onSelected: (action) {
                                    if (action == 'edit') {
                                      _showEditDialog(m);
                                    } else if (action == 'delete') {
                                      _deleteMemory(m.id);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: ListTile(
                                        leading: Icon(Icons.edit_outlined),
                                        title: Text('编辑'),
                                        contentPadding: EdgeInsets.zero,
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: ListTile(
                                        leading: Icon(Icons.delete_outline,
                                            color: theme.colorScheme.error),
                                        title: Text('删除',
                                            style: TextStyle(
                                                color:
                                                    theme.colorScheme.error)),
                                        contentPadding: EdgeInsets.zero,
                                      ),
                                    ),
                                  ],
                                ),
                                onTap: () => _showDetail(m),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(MemoryType? type, String label) {
    final selected = _filterType == type;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) {
        setState(() => _filterType = selected ? null : type);
        _loadMemories();
      },
    );
  }

  Widget _buildInfoChip(String label, Color bgColor, Color fgColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: fgColor),
      ),
    );
  }
}

class _ProjectOption {
  final String? id;
  final String name;

  const _ProjectOption({required this.id, required this.name});
}

class _MemoryDetailPage extends StatelessWidget {
  final MemoryRow memory;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _MemoryDetailPage({
    required this.memory,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('记忆详情'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: '编辑',
            onPressed: onEdit,
          ),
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
            _buildField(context, '类型', memory.type),
            _buildField(context, '来源', memory.source),
            _buildField(context, '重要度', memory.importance.toStringAsFixed(2)),
            if (memory.projectId != null)
              _buildField(context, '项目 ID', memory.projectId!),
            if (memory.sourceId != null)
              _buildField(context, '来源 ID', memory.sourceId!),
            _buildField(context, '关键词', memory.keywords ?? '无'),
            const SizedBox(height: 12),
            Text('内容', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.outline),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(memory.content),
            ),
            const SizedBox(height: 16),
            Text(
              '创建: ${_formatDateTime(memory.createdAt)}',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
            Text(
              '最后访问: ${_formatDateTime(memory.lastAccessedAt)}',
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

  Widget _buildField(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
