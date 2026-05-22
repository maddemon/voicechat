import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../config/scene_templates.dart';
import '../domain/models/project.dart';
import '../domain/models/scene_template.dart';
import '../providers/project_provider.dart';
import '../providers/chat_provider.dart';

void showCreateProjectDialog(BuildContext context) {
  showDialog(
    context: context,
    builder: (context) => const _CreateProjectDialog(),
  );
}

class _CreateProjectDialog extends StatefulWidget {
  const _CreateProjectDialog();

  @override
  State<_CreateProjectDialog> createState() => _CreateProjectDialogState();
}

class _CreateProjectDialogState extends State<_CreateProjectDialog> {
  final _nameController = TextEditingController();
  SceneType _selectedScene = SceneType.casual;
  final Map<String, TextEditingController> _fieldControllers = {};
  bool _isCreating = false;

  @override
  void initState() {
    super.initState();
    _initFieldControllers(SceneType.casual);
  }

  void _initFieldControllers(SceneType sceneType) {
    for (final c in _fieldControllers.values) {
      c.dispose();
    }
    _fieldControllers.clear();
    final template = sceneTemplates[sceneType]!;
    for (final field in template.promptFields) {
      _fieldControllers[field.key] = TextEditingController();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    for (final c in _fieldControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _collectFieldValues() {
    final values = <String, String>{};
    for (final entry in _fieldControllers.entries) {
      final text = entry.value.text.trim();
      if (text.isNotEmpty) {
        values[entry.key] = text;
      }
    }
    return values;
  }

  Future<void> _create() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final template = sceneTemplates[_selectedScene]!;
    final fieldValues = _collectFieldValues();
    final systemPrompt = fieldValues.isNotEmpty
        ? template.buildSystemPrompt(fieldValues)
        : template.defaultPrompt;

    setState(() => _isCreating = true);
    try {
      final project = await context.read<ProjectProvider>().createProject(
            CreateProjectInput(
              name: name,
              systemPrompt: systemPrompt,
              sceneType: _selectedScene,
              promptFields: fieldValues,
            ),
          );
      if (mounted) {
        context.read<ChatProvider>().loadChats(project.id);
        context.read<ChatProvider>().clearCurrentChat();
        Navigator.pop(context);
        context.go('/chat');
      }
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final templates = sceneTemplates.values.toList();

    return AlertDialog(
      title: const Text('创建主题'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: '名称',
                hintText: '例如：英语口语教练',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16.0),
            Text('选择场景', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8.0),
            Wrap(
              spacing: 8.0,
              runSpacing: 8.0,
              children: templates.map((t) {
                final selected = t.type == _selectedScene;
                return ChoiceChip(
                  avatar: Text(t.icon, style: const TextStyle(fontSize: 16.0)),
                  label: Text(t.label),
                  selected: selected,
                  onSelected: (_) {
                    setState(() {
                      _selectedScene = t.type;
                      _initFieldControllers(t.type);
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 4.0),
            Text(
              sceneTemplates[_selectedScene]!.description,
              style: TextStyle(
                fontSize: 12.0,
                color: theme.colorScheme.outline,
              ),
            ),
            ..._buildPromptFields(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _isCreating ? null : _create,
          child: _isCreating
              ? const SizedBox(
                  width: 16.0,
                  height: 16.0,
                  child: CircularProgressIndicator(strokeWidth: 2.0),
                )
              : const Text('创建'),
        ),
      ],
    );
  }

  List<Widget> _buildPromptFields() {
    final template = sceneTemplates[_selectedScene]!;
    if (template.promptFields.isEmpty) return [];

    return [
      const SizedBox(height: 16.0),
      ...template.promptFields.map((field) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: TextField(
            controller: _fieldControllers[field.key],
            decoration: InputDecoration(
              labelText: field.label + (field.required ? ' *' : ''),
              hintText: field.placeholder,
              border: const OutlineInputBorder(),
            ),
            maxLines: field.multiline ? 3 : 1,
          ),
        );
      }),
    ];
  }
}
