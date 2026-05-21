import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../domain/models/project.dart';
import '../providers/project_provider.dart';

class ProjectDetailScreen extends StatefulWidget {
  final Project project;

  const ProjectDetailScreen({super.key, required this.project});

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen> {
  late TextEditingController _nameController;
  late TextEditingController _promptController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.project.name);
    _promptController =
        TextEditingController(text: widget.project.systemPrompt);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      await context.read<ProjectProvider>().updateProject(
            id: widget.project.id,
            name: _nameController.text.trim(),
            systemPrompt: _promptController.text.trim(),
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
      type: FileType.any,
    );
    if (result != null && result.files.single.path != null) {
      if (mounted) {
        await context.read<ProjectProvider>().addDocument(
              widget.project.id,
              result.files.single.path!,
            );
      }
    }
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
        title: const Text('主题设置'),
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
                      Text('基本信息', style: theme.textTheme.titleMedium),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.psychology, color: theme.colorScheme.primary),
                      const SizedBox(width: 8.0),
                      Text('全局提示词', style: theme.textTheme.titleMedium),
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
                      Icon(Icons.description, color: theme.colorScheme.primary),
                      const SizedBox(width: 8.0),
                      Text('文档', style: theme.textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 8.0),
                  Text(
                    '上传文档作为 AI 的参考知识',
                    style: TextStyle(
                      color: theme.colorScheme.outline,
                      fontSize: 13.0,
                    ),
                  ),
                  const SizedBox(height: 12.0),
                  if (project.documents.isNotEmpty)
                    ...project.documents.map((doc) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.insert_drive_file),
                          title: Text(
                            doc.split(Platform.pathSeparator).last,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.red),
                            onPressed: () {
                              context.read<ProjectProvider>().removeDocument(
                                    widget.project.id,
                                    doc,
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
          ),
        ],
      ),
    );
  }
}
