import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class DiffViewerScreen extends StatelessWidget {
  final String projectId;
  final String filename;
  final String summary;
  final int added;
  final int removed;

  const DiffViewerScreen({
    super.key,
    required this.projectId,
    required this.filename,
    required this.summary,
    required this.added,
    required this.removed,
  });

  @override
  Widget build(BuildContext context) {
    final displayName = filename.endsWith('.md')
        ? filename.substring(0, filename.length - 3)
        : filename;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/chat'),
        ),
        title: Text('修改: $displayName'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '变更统计',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _buildStatChip(
                          '+$added',
                          Colors.green,
                          '新增',
                        ),
                        const SizedBox(width: 8),
                        _buildStatChip(
                          '-$removed',
                          Colors.red,
                          '删除',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '变更摘要',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      summary.isNotEmpty ? summary : '无变更摘要',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontFamily: 'monospace',
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatChip(String label, Color color, String tooltip) {
    return Tooltip(
      message: tooltip,
      child: Chip(
        label: Text(label),
        backgroundColor: color.withValues(alpha: 0.1),
        labelStyle: TextStyle(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}
