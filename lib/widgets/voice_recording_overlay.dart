import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/recording_provider.dart';

class VoiceRecordingOverlay extends StatefulWidget {
  const VoiceRecordingOverlay({super.key});

  @override
  State<VoiceRecordingOverlay> createState() => _VoiceRecordingOverlayState();
}

class _VoiceRecordingOverlayState extends State<VoiceRecordingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideController;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.easeOutCubic,
    ));
    _slideController.forward();
  }

  @override
  void dispose() {
    _slideController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCancelling = context.select<RecordingProvider, bool>(
      (p) => p.isCancelling,
    );
    final amplitudeNotifier =
        context.read<RecordingProvider>().amplitudeNotifier;
    final theme = Theme.of(context);

    return SlideTransition(
      position: _slideAnimation,
      child: IgnorePointer(
        ignoring: true,
        child: Container(
          height: 220,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(24),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Spacer(),
              ValueListenableBuilder<double>(
                valueListenable: amplitudeNotifier,
                builder: (context, amplitude, _) =>
                    _buildWaveform(amplitude, isCancelling),
              ),
              const SizedBox(height: 12),
              _buildRecordingPill(isCancelling),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWaveform(double amplitude, bool isCancelling) {
    const barCount = 9;
    final normalizedAmplitude = ((amplitude + 50) / 40).clamp(0.0, 1.0);
    final waveColor = isCancelling ? Colors.red : Colors.green;

    return SizedBox(
      height: 56,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(barCount, (index) {
          final jitter = (index % 2 == 0) ? 1.0 : 0.65;
          final height =
              (6.0 + (normalizedAmplitude * 50.0 * jitter)).clamp(6.0, 56.0);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 80),
            width: 5,
            height: height,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            decoration: BoxDecoration(
              color:
                  waveColor.withValues(alpha: 0.4 + normalizedAmplitude * 0.6),
              borderRadius: BorderRadius.circular(2.5),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildRecordingPill(bool isCancelling) {
    return Container(
      height: 56,
      margin: const EdgeInsets.symmetric(horizontal: 40),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: isCancelling
            ? LinearGradient(colors: [
                Colors.red.shade400,
                Colors.red.shade700,
              ])
            : LinearGradient(colors: [
                Colors.green.shade300,
                Colors.green.shade600,
              ]),
      ),
      child: Center(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isCancelling ? Icons.cancel : Icons.mic,
              color: Colors.white,
              size: 28,
            ),
            const SizedBox(width: 8),
            Text(
              isCancelling ? '松手取消' : '松开发送，上滑取消',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
