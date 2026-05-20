import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/prompt_polish_service.dart';

class FullscreenEditor extends StatefulWidget {
  final String title;
  final String initialContent;
  final Function(String) onSave;
  final bool isVoiceEnabled;

  const FullscreenEditor({
    super.key,
    required this.title,
    required this.initialContent,
    required this.onSave,
    this.isVoiceEnabled = false,
  });

  @override
  State<FullscreenEditor> createState() => _FullscreenEditorState();
}

class _FullscreenEditorState extends State<FullscreenEditor> {
  late TextEditingController _controller;
  bool _isPolishing = false;
  bool _isRecording = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialContent);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _polishContent() async {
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

  void _toggleVoiceInput() {
    // TODO: Implement actual voice recording logic using record package
    setState(() => _isRecording = !_isRecording);
    if (!_isRecording) {
      // Simulate voice input result
      _controller.text += "\n[语音输入内容]";
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            icon: _isPolishing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_awesome),
            onPressed: _isPolishing ? null : _polishContent,
            tooltip: 'AI 润色',
          ),
          if (widget.isVoiceEnabled)
            IconButton(
              icon: Icon(_isRecording ? Icons.mic : Icons.mic_none),
              color: _isRecording ? Colors.red : null,
              onPressed: _toggleVoiceInput,
              tooltip: '语音输入',
            ),
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: () {
              widget.onSave(_controller.text);
              Navigator.pop(context);
            },
            tooltip: '保存',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: TextField(
          controller: _controller,
          maxLines: null,
          expands: true,
          decoration: const InputDecoration(
            hintText: '在此输入内容...',
            border: OutlineInputBorder(),
          ),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}
