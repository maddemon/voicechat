import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsFeedbackSheet extends StatefulWidget {
  const SettingsFeedbackSheet({super.key});

  @override
  State<SettingsFeedbackSheet> createState() => _SettingsFeedbackSheetState();
}

class _SettingsFeedbackSheetState extends State<SettingsFeedbackSheet> {
  final _contentController = TextEditingController();
  final _contactController = TextEditingController();
  String _selectedType = '问题反馈';

  @override
  void dispose() {
    _contentController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final content = _contentController.text.trim();
    if (content.isEmpty) return;

    final contact = _contactController.text.trim();
    final body = StringBuffer()
      ..writeln('反馈类型: $_selectedType')
      ..writeln()
      ..writeln(content);
    if (contact.isNotEmpty) {
      body.writeln();
      body.writeln('联系方式: $contact');
    }

    final uri = Uri.parse(
      'mailto:feedback@voicechat.app?subject=VoiceChat 反馈 - $_selectedType&body=${Uri.encodeComponent(body.toString())}',
    );

    try {
      await launchUrl(uri);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法打开邮件客户端')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('意见反馈', style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: _selectedType,
            decoration: const InputDecoration(
              labelText: '反馈类型',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: '问题反馈', child: Text('问题反馈')),
              DropdownMenuItem(value: '功能建议', child: Text('功能建议')),
              DropdownMenuItem(value: '其他', child: Text('其他')),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _selectedType = value);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _contentController,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: '反馈内容 *',
              hintText: '请详细描述你的问题或建议...',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _contactController,
            decoration: const InputDecoration(
              labelText: '联系方式（可选）',
              hintText: '邮箱地址，便于我们回复你',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed:
                  _contentController.text.trim().isEmpty ? null : _submit,
              child: const Text('提交反馈'),
            ),
          ),
        ],
      ),
    );
  }
}
