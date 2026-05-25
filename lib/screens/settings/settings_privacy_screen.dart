import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class SettingsPrivacyScreen extends StatefulWidget {
  const SettingsPrivacyScreen({super.key});

  @override
  State<SettingsPrivacyScreen> createState() => _SettingsPrivacyScreenState();
}

class _SettingsPrivacyScreenState extends State<SettingsPrivacyScreen> {
  Map<Permission, PermissionStatus> _statuses = {};

  @override
  void initState() {
    super.initState();
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    final permissions = [
      Permission.microphone,
      Permission.notification,
      Permission.bluetooth,
      Permission.storage,
    ];

    final results = <Permission, PermissionStatus>{};
    for (final p in permissions) {
      results[p] = await p.status;
    }
    if (mounted) setState(() => _statuses = results);
  }

  Future<void> _openSettings(Permission permission) async {
    await openAppSettings();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('隐私与权限')),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Card(
            child: Column(
              children: [
                _buildPermissionTile(
                  context,
                  icon: Icons.mic,
                  title: '麦克风',
                  subtitle: '用于语音输入和录音',
                  permission: Permission.microphone,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _buildPermissionTile(
                  context,
                  icon: Icons.notifications_outlined,
                  title: '通知',
                  subtitle: '用于后台运行通知',
                  permission: Permission.notification,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _buildPermissionTile(
                  context,
                  icon: Icons.bluetooth,
                  title: '蓝牙',
                  subtitle: '用于连接蓝牙耳机',
                  permission: Permission.bluetooth,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _buildPermissionTile(
                  context,
                  icon: Icons.storage_outlined,
                  title: '存储',
                  subtitle: '用于保存语音模型和文件',
                  permission: Permission.storage,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('数据说明', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    '所有语音数据和对话内容仅存储在本地设备，'
                    '不会上传至我们的服务器。API Key 使用设备加密存储。',
                    style: TextStyle(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      fontSize: 13,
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

  Widget _buildPermissionTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Permission permission,
  }) {
    final status = _statuses[permission];
    final isGranted = status == PermissionStatus.granted ||
        status == PermissionStatus.limited;

    return ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 13)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isGranted
                  ? Colors.green.withValues(alpha: 0.1)
                  : Colors.orange.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              isGranted ? '已授权' : '未授权',
              style: TextStyle(
                fontSize: 12,
                color: isGranted ? Colors.green : Colors.orange,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right, size: 20),
        ],
      ),
      onTap: () => _openSettings(permission),
    );
  }
}
