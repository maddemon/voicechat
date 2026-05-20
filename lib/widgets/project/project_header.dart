import 'package:flutter/material.dart';
import '../../domain/models/project.dart';

class ProjectHeader extends StatelessWidget {
  final Project project;
  final VoidCallback onEditPrompt;

  const ProjectHeader({
    super.key,
    required this.project,
    required this.onEditPrompt,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.folder, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              project.name,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                project.systemPrompt.isNotEmpty
                    ? '提示词: ${project.systemPrompt}'
                    : '暂无自定义提示词',
                style: TextStyle(
                  color: theme.colorScheme.outline,
                  fontSize: 13,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            InkWell(
              onTap: onEditPrompt,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(Icons.edit,
                    size: 16, color: theme.colorScheme.primary),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
