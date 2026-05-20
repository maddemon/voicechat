import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../domain/models/project.dart';
import '../../providers/project_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/prompt_polish_service.dart';

class EditPromptDialog extends StatefulWidget {
  final Project project;

  const EditPromptDialog({super.key, required this.project});

  @override
  State<EditPromptDialog> createState() => _EditPromptDialogState();
}

class _EditPromptDialogState extends State<EditPromptDialog> {
  late TextEditingController _controller;
  bool _isPolishing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.project.systemPrompt);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _polishPrompt() async {
    setState(() => _isPolishing = true);
    try {
      final apiKey = context.read<SettingsProvider>().apiKey;
      final service = PromptPolishService(apiKey: apiKey);
      final polished = await service.polish(_controller.text);
      if (mounted) {
        _controller.text = polished;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('润色失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPolishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑全局提示词'),
      content: TextField(
        controller: _controller,
        maxLines: 5,
        decoration: const InputDecoration(
          hintText: '例如：你是一个英语口语教练...',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _isPolishing ? null : _polishPrompt,
          child: _isPolishing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('AI 润色'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () async {
            await context.read<ProjectProvider>().updateProject(
                  id: widget.project.id,
                  systemPrompt: _controller.text.trim(),
                );
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
