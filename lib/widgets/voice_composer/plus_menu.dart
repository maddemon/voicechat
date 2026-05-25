import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/models/settings.dart';
import '../../providers/settings_provider.dart';

class PlusMenu extends StatelessWidget {
  final bool searchEnabled;
  final ValueChanged<bool> onSearchChanged;
  final bool deepThinkingEnabled;
  final ValueChanged<bool> onDeepThinkingChanged;
  final bool supportsMultimodal;
  final VoidCallback? onCameraCapture;
  final VoidCallback? onImagePicker;
  final VoidCallback? onFilePicker;

  const PlusMenu({
    super.key,
    required this.searchEnabled,
    required this.onSearchChanged,
    required this.deepThinkingEnabled,
    required this.onDeepThinkingChanged,
    this.supportsMultimodal = false,
    this.onCameraCapture,
    this.onImagePicker,
    this.onFilePicker,
  });

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.read<SettingsProvider>();
    final hasSearchConfig =
        settingsProvider.settings.searchEngine == SearchEngine.duckduckgo ||
            settingsProvider.settings.searchApiKey.isNotEmpty;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (supportsMultimodal) ...[
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('拍照'),
              onTap: () {
                Navigator.pop(context);
                onCameraCapture?.call();
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('相册'),
              onTap: () {
                Navigator.pop(context);
                onImagePicker?.call();
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: const Text('文件'),
              onTap: () {
                Navigator.pop(context);
                onFilePicker?.call();
              },
            ),
            const Divider(),
          ],
          ListTile(
            leading: Icon(
              Icons.language,
              color: hasSearchConfig ? null : Colors.grey,
            ),
            title: Text(
              '联网搜索',
              style: TextStyle(
                color: hasSearchConfig ? null : Colors.grey,
              ),
            ),
            trailing: hasSearchConfig
                ? Switch(
                    value: searchEnabled,
                    onChanged: (value) {
                      onSearchChanged(value);
                      Navigator.pop(context);
                    },
                  )
                : const Icon(Icons.block, color: Colors.grey),
            onTap: hasSearchConfig
                ? () {
                    onSearchChanged(!searchEnabled);
                    Navigator.pop(context);
                  }
                : () {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('请先在设置中配置联网搜索')),
                    );
                  },
          ),
          ListTile(
            leading: Icon(
              Icons.psychology,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: const Text('深度思考'),
            trailing: Switch(
              value: deepThinkingEnabled,
              onChanged: (value) {
                onDeepThinkingChanged(value);
                Navigator.pop(context);
              },
            ),
            onTap: () {
              onDeepThinkingChanged(!deepThinkingEnabled);
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}
