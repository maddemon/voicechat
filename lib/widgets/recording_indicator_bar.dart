import 'dart:math' show sin;

import 'package:flutter/material.dart';

enum RecordingIndicatorState {
  hidden,
  recording,
  cancelling,
  invalidSpeech,
}

class RecordingIndicatorBar extends StatefulWidget {
  final ValueNotifier<double> amplitudeNotifier;
  final RecordingIndicatorState state;
  final String? hint;

  const RecordingIndicatorBar({
    super.key,
    required this.amplitudeNotifier,
    required this.state,
    this.hint,
  });

  @override
  State<RecordingIndicatorBar> createState() => _RecordingIndicatorBarState();
}

class _RecordingIndicatorBarState extends State<RecordingIndicatorBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    ));
    if (widget.state != RecordingIndicatorState.hidden) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(RecordingIndicatorBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state == RecordingIndicatorState.hidden &&
        widget.state != RecordingIndicatorState.hidden) {
      _controller.forward();
    } else if (oldWidget.state != RecordingIndicatorState.hidden &&
        widget.state == RecordingIndicatorState.hidden) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _hintText {
    if (widget.hint != null) return widget.hint!;
    switch (widget.state) {
      case RecordingIndicatorState.recording:
        return '';
      case RecordingIndicatorState.cancelling:
        return '已取消';
      case RecordingIndicatorState.invalidSpeech:
        return '识别到无效语音';
      case RecordingIndicatorState.hidden:
        return '';
    }
  }

  Color get _waveColor {
    switch (widget.state) {
      case RecordingIndicatorState.recording:
        return Colors.green;
      case RecordingIndicatorState.cancelling:
        return Colors.red;
      case RecordingIndicatorState.invalidSpeech:
        return Colors.red;
      case RecordingIndicatorState.hidden:
        return Colors.transparent;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.state == RecordingIndicatorState.hidden &&
        !_controller.isAnimating) {
      return const SizedBox.shrink();
    }

    return SlideTransition(
      position: _slideAnimation,
      child: SizedBox(
        height: 40,
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 24,
              child: ValueListenableBuilder<double>(
                valueListenable: widget.amplitudeNotifier,
                builder: (context, amplitude, _) {
                  return CustomPaint(
                    painter: _BarWaveformPainter(
                      amplitude: amplitude,
                      color: _waveColor,
                    ),
                  );
                },
              ),
            ),
            Text(
              _hintText,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: Theme.of(context).colorScheme.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarWaveformPainter extends CustomPainter {
  _BarWaveformPainter({required this.amplitude, required this.color});

  final double amplitude;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (color == Colors.transparent) return;

    const barCount = 30;
    const barWidth = 2.0;
    const gap = 4.0;
    const totalWidth = barCount * (barWidth + gap) - gap;
    final startX = (size.width - totalWidth) / 2;

    if (startX < 0) return;

    final paint = Paint()
      ..color = color.withValues(alpha: 0.5 + amplitude * 0.5)
      ..style = PaintingStyle.fill;

    final baseSwing = amplitude * 20.0;
    for (var i = 0; i < barCount; i++) {
      final barFactor =
          0.65 + 0.35 * sin(i * 1.414 + amplitude * 8);
      final barHeight = baseSwing * barFactor + 3.0;
      final x = startX + i * (barWidth + gap);
      final y = size.height - barHeight;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y.clamp(0, size.height), barWidth,
              barHeight.clamp(0, size.height)),
          const Radius.circular(1),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarWaveformPainter oldDelegate) =>
      oldDelegate.amplitude != amplitude || oldDelegate.color != color;
}
