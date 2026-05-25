import 'package:flutter/material.dart';

import '../../domain/models/provider_config.dart';
import 'status_badge.dart';

class ProviderConfigCard extends StatelessWidget {
  final ProviderConfig config;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;

  const ProviderConfigCard({
    super.key,
    required this.config,
    this.onDelete,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Expanded(
                  child: Text(config.name, style: theme.textTheme.titleMedium),
                ),
                StatusBadge(
                  isReady: config.apiKey.isNotEmpty,
                  readyText: '已就绪',
                  pendingText: '待配置',
                ),
                if (onEdit != null)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: onEdit,
                    tooltip: '编辑',
                  ),
                if (onDelete != null)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: onDelete,
                    tooltip: '删除',
                  ),
              ],
            ),
            const SizedBox(height: 8.0),
            Text(
              config.baseUrl,
              style:
                  TextStyle(color: theme.colorScheme.outline, fontSize: 13.0),
            ),
            if (config.modelIds.isNotEmpty) ...[
              const SizedBox(height: 4.0),
              Wrap(
                spacing: 4.0,
                children: config.modelIds
                    .map((id) => Chip(
                          label: Text(id, style: const TextStyle(fontSize: 11)),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ))
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
