import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../config/scene_templates.dart';
import '../domain/models/project.dart';
import '../domain/models/scene_template.dart';
import '../providers/project_provider.dart';
import '../services/document_service.dart';
import '../widgets/structured_prompt_editor.dart';

class ProjectDetailScreen extends StatefulWidget {
  final Project project;

  const ProjectDetailScreen({super.key, required this.project});

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen> {
  late TextEditingController _nameController;
  late TextEditingController _promptController;
  late SceneType _selectedScene;
  late Map<String, String> _promptFieldValues;
  Map<String, String> _docDisplayNames = {};
  bool _isSaving = false;
  bool _useStructuredEditor = true;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.project.name);
    _promptController =
        TextEditingController(text: widget.project.systemPrompt);
    _selectedScene = widget.project.sceneType;
    _promptFieldValues = Map.from(widget.project.promptFields);
    _loadDocDisplayNames();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _loadDocDisplayNames() async {
    if (widget.project.documents.isEmpty) {
      if (mounted) setState(() => _docDisplayNames = {});
      return;
    }
    try {
      final documentService = GetIt.instance<DocumentService>();
      final metas = await documentService.listDocumentMetas(widget.project.id);
      final names = <String, String>{};
      for (final meta in metas) {
        names[meta.id] = meta.displayName ?? meta.id;
      }
      if (mounted) setState(() => _docDisplayNames = names);
    } catch (_) {}
  }

  SceneTemplate get _currentTemplate =>
      sceneTemplates[_selectedScene] ?? sceneTemplates[SceneType.casual]!;

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      String systemPrompt;
      if (_useStructuredEditor && _promptFieldValues.isNotEmpty) {
        systemPrompt = _currentTemplate.buildSystemPrompt(_promptFieldValues);
      } else if (_useStructuredEditor) {
        systemPrompt = _currentTemplate.defaultPrompt;
      } else {
        systemPrompt = _promptController.text.trim();
      }

      await context.read<ProjectProvider>().updateProject(
            id: widget.project.id,
            name: _nameController.text.trim(),
            systemPrompt: systemPrompt,
            sceneType: _selectedScene,
            promptFields: _useStructuredEditor ? _promptFieldValues : {},
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已保存')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['md', 'txt'],
    );
    if (result != null && result.files.single.path != null) {
      if (mounted) {
        await context.read<ProjectProvider>().addDocument(
              widget.project.id,
              result.files.single.path!,
            );
        _loadDocDisplayNames();
      }
    }
  }

  void _onSceneChanged(SceneType newScene) {
    setState(() {
      _selectedScene = newScene;
      final template = sceneTemplates[newScene]!;
      final preserved = <String, String>{};
      for (final field in template.promptFields) {
        if (_promptFieldValues.containsKey(field.key)) {
          preserved[field.key] = _promptFieldValues[field.key]!;
        }
      }
      _promptFieldValues = preserved;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final project = context.watch<ProjectProvider>().projects.firstWhere(
          (p) => p.id == widget.project.id,
          orElse: () => widget.project,
        );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          '主题设置',
          style: theme.textTheme.titleSmall,
        ),
        actions: [
          IconButton(
            icon: _isSaving
                ? const SizedBox(
                    width: 20.0,
                    height: 20.0,
                    child: CircularProgressIndicator(strokeWidth: 2.0),
                  )
                : const Icon(Icons.save),
            onPressed: _isSaving ? null : _save,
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
                  Row(
                    children: [
                      Icon(Icons.info_outline,
                          color: theme.colorScheme.primary),
                      const SizedBox(width: 8.0),
                      Text('基本信息', style: theme.textTheme.titleSmall),
                    ],
                  ),
                  const SizedBox(height: 16.0),
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: '名称',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16.0),
          _buildSceneCard(theme),
          const SizedBox(height: 16.0),
          _buildPromptCard(theme),
          const SizedBox(height: 16.0),
          _buildDocumentCard(theme, project),
        ],
      ),
    );
  }

  Widget _buildSceneCard(ThemeData theme) {
    final templates = sceneTemplates.values.toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.category, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text('场景', style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 12.0),
            Wrap(
              spacing: 8.0,
              runSpacing: 8.0,
              children: templates.map((t) {
                final selected = t.type == _selectedScene;
                return ChoiceChip(
                  avatar: Text(t.icon, style: const TextStyle(fontSize: 16.0)),
                  label: Text(t.label),
                  selected: selected,
                  onSelected: (_) => _onSceneChanged(t.type),
                );
              }).toList(),
            ),
            const SizedBox(height: 4.0),
            Text(
              _currentTemplate.description,
              style: TextStyle(
                fontSize: 12.0,
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromptCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.psychology, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text('全局提示词', style: theme.textTheme.titleSmall),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _useStructuredEditor = !_useStructuredEditor;
                      if (!_useStructuredEditor) {
                        _promptController.text = _promptFieldValues.isNotEmpty
                            ? _currentTemplate
                                .buildSystemPrompt(_promptFieldValues)
                            : _currentTemplate.defaultPrompt;
                      }
                    });
                  },
                  child: Text(
                    _useStructuredEditor ? '自由编辑' : '结构化编辑',
                    style: const TextStyle(fontSize: 12.0),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8.0),
            Text(
              'System Prompt 会在每次对话时作为上下文发送给 AI',
              style: TextStyle(
                color: theme.colorScheme.outline,
                fontSize: 13.0,
              ),
            ),
            const SizedBox(height: 12.0),
            if (_useStructuredEditor)
              StructuredPromptEditor(
                template: _currentTemplate,
                initialValues: _promptFieldValues,
                onChanged: (values) {
                  _promptFieldValues = values;
                },
              )
            else
              TextField(
                controller: _promptController,
                decoration: const InputDecoration(
                  hintText: '例如：你是一个英语口语教练...',
                  border: OutlineInputBorder(),
                ),
                maxLines: 5,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentCard(ThemeData theme, Project project) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.description, color: theme.colorScheme.primary),
                const SizedBox(width: 8.0),
                Text('文档', style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 8.0),
            Text(
              '支持 Markdown (.md) 和纯文本 (.txt) 格式',
              style: TextStyle(
                color: theme.colorScheme.outline,
                fontSize: 13.0,
              ),
            ),
            const SizedBox(height: 12.0),
            if (project.documents.isNotEmpty)
              ...project.documents.map((docId) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.insert_drive_file),
                    title: Text(
                      _docDisplayNames[docId] ?? docId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () {
                        context.read<ProjectProvider>().removeDocument(
                              widget.project.id,
                              docId,
                            );
                      },
                    ),
                  ))
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Column(
                  children: [
                    Text(
                      '和 AI 聊天时会自动创建和修改文档',
                      style: TextStyle(
                        color: theme.colorScheme.outline,
                        fontSize: 13.0,
                      ),
                    ),
                    const SizedBox(height: 4.0),
                    Text(
                      '试试说：帮我创建一个角色设定文档',
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontSize: 13.0,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8.0),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _pickDocument,
                icon: const Icon(Icons.upload_file),
                label: const Text('上传文档'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
