import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app_scaffold.dart';
import '../../config/model_registry.dart';
import '../../injection.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../database/daos/provider_config_dao.dart';
import '../../utils/token_format.dart';

class ChatAppBar extends StatefulWidget implements PreferredSizeWidget {
  final VoidCallback onNewChat;

  const ChatAppBar({
    super.key,
    required this.onNewChat,
  });

  @override
  State<ChatAppBar> createState() => _ChatAppBarState();

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 20);
}

class _ChatAppBarState extends State<ChatAppBar> {
  List<String> _availableModels = [];

  @override
  void initState() {
    super.initState();
    _loadAvailableModels();
  }

  Future<void> _loadAvailableModels() async {
    final dao = getIt<ProviderConfigDao>();
    final providers = await dao.getAll();
    final providerIds =
        providers.map((p) => p.name.trim().toLowerCase()).toList();
    if (mounted) {
      setState(() {
        _availableModels = ModelRegistry.getAvailableModels(providerIds)
            .map((m) => m.id)
            .toList();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: GoRouterState.of(context).matchedLocation == '/settings'
          ? IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => context.go('/chat'),
            )
          : IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () => dualSidebarKey.currentState?.openLeftSidebar(),
            ),
      title: _buildTitle(context),
      centerTitle: true,
      actions: [
        _buildContextProgress(context),
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: widget.onNewChat,
          tooltip: '新对话',
        ),
      ],
    );
  }

  Widget _buildContextProgress(BuildContext context) {
    return Consumer<ChatProvider>(
      builder: (context, chatProvider, _) {
        if (chatProvider.currentChat == null ||
            chatProvider.maxContextTokens == 0) {
          return const SizedBox.shrink();
        }
        final ratio = chatProvider.contextUsageRatio;
        final percentDouble = ratio * 100;
        final percentDisplay = percentDouble > 0 && percentDouble < 1
            ? '<1'
            : percentDouble.round().toString();
        final color = _getProgressColor(ratio);
        return GestureDetector(
          onTap: () => _showUsageDetail(context, chatProvider),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CustomPaint(
                    painter: _ContextProgressPainter(
                      progress: ratio,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Text(
                  '$percentDisplay%',
                  style: TextStyle(fontSize: 11, color: color),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _getProgressColor(double ratio) {
    if (ratio > 0.8) return Colors.red;
    if (ratio > 0.5) return Colors.orange;
    return Colors.green;
  }

  void _showUsageDetail(BuildContext context, ChatProvider chatProvider) {
    final colorScheme = Theme.of(context).colorScheme;
    final contextTokens = chatProvider.contextTokens;
    final maxTokens = chatProvider.maxContextTokens;
    final completionTokens = chatProvider.completionTokens;
    final cachedTokens = chatProvider.cachedTokens;

    showModalBottomSheet(
      context: context,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '上下文用量详情',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Divider(),
              _buildDetailRow(
                '已用 Token',
                '${formatTokens(contextTokens)} / ${formatTokens(maxTokens)}',
                colorScheme,
              ),
              _buildDetailRow(
                '输入 Token',
                formatTokens(contextTokens),
                colorScheme,
              ),
              _buildDetailRow(
                '输出 Token',
                formatTokens(completionTokens),
                colorScheme,
              ),
              if (cachedTokens != null)
                _buildDetailRow(
                  '缓存命中',
                  '${formatTokens(cachedTokens)} (${(chatProvider.cacheHitRate * 100).toStringAsFixed(1)}%)',
                  colorScheme,
                )
              else
                _buildDetailRow(
                  '缓存命中',
                  '—（当前模型不支持）',
                  colorScheme,
                ),
              const SizedBox(height: 8),
              Text(
                '注：同一对话的连续请求，前缀匹配部分可命中 DeepSeek 缓存，不重复计费',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(
    String label,
    String value,
    ColorScheme colorScheme,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: colorScheme.onSurfaceVariant)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildTitle(BuildContext context) {
    return Consumer<ChatProvider>(
      builder: (context, chatProvider, _) {
        final chat = chatProvider.currentChat;
        if (chat == null) {
          return const SizedBox.shrink();
        }

        return GestureDetector(
          onTap: () => _showModelSelector(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                chat.title,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
              Consumer<SettingsProvider>(
                builder: (context, settingsProvider, _) {
                  final currentModel = settingsProvider.currentModel;
                  final modelInfo = ModelRegistry.get(currentModel);
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        modelInfo.displayName,
                        style:
                            const TextStyle(fontSize: 11, color: Colors.blue),
                      ),
                      const Icon(Icons.arrow_drop_down,
                          size: 16, color: Colors.blue),
                    ],
                  );
                },
              ),
            ],
          ),
          behavior: HitTestBehavior.opaque,
        );
      },
    );
  }

  void _showModelSelector(BuildContext context) {
    if (_availableModels.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先添加厂商和 API Key')),
      );
      return;
    }
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
          100, kToolbarHeight + 40, 100, kToolbarHeight + 40),
      items: _availableModels.map((modelId) {
        final modelInfo = ModelRegistry.get(modelId);
        return PopupMenuItem<String>(
          value: modelId,
          child: Text(modelInfo.displayName),
        );
      }).toList(),
    ).then((selectedModel) async {
      if (selectedModel != null) {
        final settingsProvider = context.read<SettingsProvider>();
        await settingsProvider.setCurrentModel(selectedModel);
        final dao = getIt<ProviderConfigDao>();
        final config = await dao.getByModelId(selectedModel);
        if (config != null) {
          context.read<ChatProvider>().updateApiKey(config.apiKey);
        }
      }
    });
  }
}

class _ContextProgressPainter extends CustomPainter {
  final double progress;
  final Color color;

  static const double strokeWidth = 2.0;

  const _ContextProgressPainter({
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (min(size.width, size.height) - strokeWidth) / 2;

    final bgPaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, bgPaint);

    if (progress > 0) {
      final fgPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -pi / 2,
        2 * pi * progress.clamp(0.0, 1.0),
        false,
        fgPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_ContextProgressPainter oldDelegate) =>
      progress != oldDelegate.progress || color != oldDelegate.color;
}
