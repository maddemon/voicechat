import 'package:flutter/material.dart';
import '../domain/models/scene_template.dart';

class StructuredPromptEditor extends StatefulWidget {
  final SceneTemplate template;
  final Map<String, String> initialValues;
  final ValueChanged<Map<String, String>> onChanged;

  const StructuredPromptEditor({
    super.key,
    required this.template,
    this.initialValues = const {},
    required this.onChanged,
  });

  @override
  State<StructuredPromptEditor> createState() => _StructuredPromptEditorState();
}

class _StructuredPromptEditorState extends State<StructuredPromptEditor> {
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  void _initControllers() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    for (final field in widget.template.promptFields) {
      _controllers[field.key] = TextEditingController(
        text: widget.initialValues[field.key] ?? '',
      );
    }
  }

  @override
  void didUpdateWidget(covariant StructuredPromptEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.template.type != widget.template.type) {
      _initControllers();
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _collectValues() {
    final values = <String, String>{};
    for (final entry in _controllers.entries) {
      final text = entry.value.text.trim();
      if (text.isNotEmpty) {
        values[entry.key] = text;
      }
    }
    return values;
  }

  void _notifyChanged() {
    widget.onChanged(_collectValues());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (widget.template.promptFields.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        child: Text(
          '此场景无结构化提示词字段',
          style: TextStyle(
            color: theme.colorScheme.outline,
            fontSize: 13.0,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widget.template.promptFields.map((field) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: TextField(
            controller: _controllers[field.key],
            decoration: InputDecoration(
              labelText: field.label + (field.required ? ' *' : ''),
              hintText: field.placeholder,
              border: const OutlineInputBorder(),
            ),
            maxLines: field.multiline ? 3 : 1,
            onChanged: (_) => _notifyChanged(),
          ),
        );
      }).toList(),
    );
  }
}
