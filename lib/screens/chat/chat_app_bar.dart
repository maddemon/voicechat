import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app_scaffold.dart';
import '../../providers/chat_provider.dart';
import '../../providers/voice_chat_orchestrator.dart';
import '../../utils/token_format.dart';

class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback onNewChat;

  const ChatAppBar({
    super.key,
    required this.onNewChat,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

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
        _buildBluetoothIcon(context),
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: onNewChat,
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

  Widget _buildBluetoothIcon(BuildContext context) {
    return Consumer<VoiceChatOrchestrator>(
      builder: (context, orchestrator, _) {
        final mode = orchestrator.mode;
        final isInConversation = mode != ConversationMode.idle;

        if (!isInConversation) {
          return const SizedBox.shrink();
        }

        Color iconColor;
        switch (mode) {
          case ConversationMode.recording:
            iconColor = Colors.green;
          case ConversationMode.speaking:
            iconColor = Colors.purple;
          case ConversationMode.processing:
            iconColor = Colors.orange;
          case ConversationMode.listening:
            iconColor = Colors.blue;
          default:
            iconColor = Colors.green;
        }

        return IconButton(
          icon: Icon(
            Icons.headset_mic,
            color: iconColor,
          ),
          onPressed: () => orchestrator.toggleConversationMode(),
          tooltip: '退出对话模式',
        );
      },
    );
  }

  Widget _buildTitle(BuildContext context) {
    return Consumer<ChatProvider>(
      builder: (context, chatProvider, _) {
        final chat = chatProvider.currentChat;
        if (chat == null) {
          return const SizedBox.shrink();
        }
        return Text(chat.title);
      },
    );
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
