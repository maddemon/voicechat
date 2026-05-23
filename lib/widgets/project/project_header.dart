import 'package:flutter/material.dart';

import '../../config/scene_templates.dart';
import '../../domain/models/project.dart';

class ProjectHeader extends StatelessWidget {
  final Project project;
  final VoidCallback onEditProject;

  const ProjectHeader({
    super.key,
    required this.project,
    required this.onEditProject,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              sceneTemplates[project.sceneType]?.icon ?? '💬',
              style: const TextStyle(fontSize: 24.0),
            ),
            const SizedBox(width: 8),
            Text(
              project.name,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: onEditProject,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.settings,
                    size: 20, color: theme.colorScheme.primary),
              ),
            ),
          ],
        ),
        if (project.systemPrompt.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            '提示词: ${project.systemPrompt}',
            style: TextStyle(
              color: theme.colorScheme.outline,
              fontSize: 13,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
  }
}
