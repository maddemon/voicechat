import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../config/scene_templates.dart';
import '../domain/models/project.dart';
import '../domain/models/scene_template.dart';
import '../providers/project_provider.dart';
import '../providers/chat_provider.dart';

class CreateProjectScreen extends StatefulWidget {
  const CreateProjectScreen({super.key});

  @override
  State<CreateProjectScreen> createState() => _CreateProjectScreenState();
}

class _CreateProjectScreenState extends State<CreateProjectScreen> {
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

  bool get _canCreate {
    if (_nameController.text.trim().isEmpty) return false;
    final template = sceneTemplates[_selectedScene]!;
    for (final field in template.promptFields) {
      if (field.required) {
        final controller = _fieldControllers[field.key];
        if (controller == null || controller.text.trim().isEmpty) return false;
      }
    }
    return true;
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
    final currentTemplate = sceneTemplates[_selectedScene]!;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.go('/projects'),
        ),
        title: Text('创建主题', style: Theme.of(context).textTheme.titleSmall),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: FilledButton(
              onPressed: _isCreating || !_canCreate ? null : _create,
              child: _isCreating
                  ? const SizedBox(
                      width: 16.0,
                      height: 16.0,
                      child: CircularProgressIndicator(strokeWidth: 2.0),
                    )
                  : const Text('创建'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: '名称',
                      hintText: '例如：英语口语教练',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16.0),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.category, color: theme.colorScheme.primary),
                      const SizedBox(width: 8.0),
                      Text('选择场景', style: theme.textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 12.0),
                  ...templates.map((t) {
                    final selected = t.type == _selectedScene;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12.0),
                        onTap: () {
                          setState(() {
                            _selectedScene = t.type;
                            _initFieldControllers(t.type);
                          });
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12.0),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: selected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.outlineVariant,
                              width: selected ? 2.0 : 1.0,
                            ),
                            borderRadius: BorderRadius.circular(12.0),
                            color: selected
                                ? theme.colorScheme.primaryContainer
                                    .withValues(alpha: 0.3)
                                : null,
                          ),
                          child: Row(
                            children: [
                              Text(t.icon,
                                  style: const TextStyle(fontSize: 24.0)),
                              const SizedBox(width: 12.0),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.label,
                                      style: TextStyle(
                                        fontWeight: selected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                    ),
                                    Text(
                                      t.description,
                                      style: TextStyle(
                                        fontSize: 12.0,
                                        color: theme.colorScheme.outline,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (selected)
                                Icon(Icons.check_circle,
                                    color: theme.colorScheme.primary),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          if (currentTemplate.promptFields.isNotEmpty) ...[
            const SizedBox(height: 16.0),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.psychology,
                            color: theme.colorScheme.primary),
                        const SizedBox(width: 8.0),
                        Text('提示词设置', style: theme.textTheme.titleMedium),
                      ],
                    ),
                    const SizedBox(height: 8.0),
                    Text(
                      '根据场景填写关键信息，系统会自动生成提示词',
                      style: TextStyle(
                        color: theme.colorScheme.outline,
                        fontSize: 13.0,
                      ),
                    ),
                    const SizedBox(height: 12.0),
                    ...currentTemplate.promptFields.map((field) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: TextField(
                          controller: _fieldControllers[field.key],
                          decoration: InputDecoration(
                            labelText:
                                field.label + (field.required ? ' *' : ''),
                            hintText: field.placeholder,
                            border: const OutlineInputBorder(),
                          ),
                          maxLines: field.multiline ? 3 : 1,
                          onChanged: (_) => setState(() {}),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
