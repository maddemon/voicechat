import 'dart:math' show pi;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/voice_chat_orchestrator.dart';

class ConversationModeIcon extends StatefulWidget {
  const ConversationModeIcon({super.key});

  @override
  State<ConversationModeIcon> createState() => _ConversationModeIconState();
}

class _ConversationModeIconState extends State<ConversationModeIcon>
    with TickerProviderStateMixin {
  AnimationController? _breathingController;
  AnimationController? _rippleController;
  AnimationController? _rotationController;
  ConversationMode _currentMode = ConversationMode.idle;

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  void _disposeControllers() {
    _breathingController?.dispose();
    _rippleController?.dispose();
    _rotationController?.dispose();
    _breathingController = null;
    _rippleController = null;
    _rotationController = null;
  }

  Color _colorForMode(ConversationMode mode) {
    switch (mode) {
      case ConversationMode.idle:
        return Colors.grey;
      case ConversationMode.listening:
        return Colors.blue;
      case ConversationMode.recording:
        return Colors.green;
      case ConversationMode.processing:
        return Colors.orange;
      case ConversationMode.speaking:
        return Colors.purple;
    }
  }

  void _updateAnimation(ConversationMode mode) {
    _disposeControllers();

    switch (mode) {
      case ConversationMode.idle:
        break;
      case ConversationMode.listening:
        _breathingController = AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1200),
        )..repeat(reverse: true);
        break;
      case ConversationMode.recording:
        _rippleController = AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 800),
        )..repeat();
        break;
      case ConversationMode.processing:
        _rotationController = AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 600),
        )..repeat();
        break;
      case ConversationMode.speaking:
        _breathingController = AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1200),
        )..repeat(reverse: true);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<VoiceChatOrchestrator>(
      builder: (context, orchestrator, _) {
        final mode = orchestrator.mode;
        if (mode != _currentMode) {
          _currentMode = mode;
          _updateAnimation(mode);
        }

        return GestureDetector(
          onTap: () => orchestrator.toggleConversationMode(),
          child: _buildAnimatedIcon(mode),
        );
      },
    );
  }

  Widget _buildAnimatedIcon(ConversationMode mode) {
    final color = _colorForMode(mode);

    if (mode == ConversationMode.idle) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(
          Icons.phone_in_talk,
          color: Colors.grey,
          size: 20,
        ),
      );
    }

    if (mode == ConversationMode.recording && _rippleController != null) {
      return _buildRippleIcon(_rippleController!, color);
    }

    if (mode == ConversationMode.processing && _rotationController != null) {
      return _buildRotationIcon(_rotationController!, color);
    }

    if (_breathingController != null) {
      return _buildBreathingIcon(_breathingController!, color);
    }

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Icon(
        Icons.phone_in_talk,
        color: color,
        size: 20,
      ),
    );
  }

  Widget _buildBreathingIcon(AnimationController controller, Color color) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final scale = 1.0 + (controller.value * 0.15);
        return Transform.scale(
          scale: scale,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              Icons.phone_in_talk,
              color: color,
              size: 20,
            ),
          ),
        );
      },
    );
  }

  Widget _buildRippleIcon(AnimationController controller, Color color) {
    return CustomPaint(
      size: const Size(36, 36),
      painter: _RipplePainter(
        animation: controller,
        color: color,
      ),
      child: const Center(
        child: Padding(
          padding: EdgeInsets.all(8),
          child: Icon(
            Icons.phone_in_talk,
            color: Colors.white,
            size: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildRotationIcon(AnimationController controller, Color color) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return Transform.rotate(
          angle: controller.value * 2 * pi,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              Icons.phone_in_talk,
              color: color,
              size: 20,
            ),
          ),
        );
      },
    );
  }
}

class _RipplePainter extends CustomPainter {
  final Animation<double> animation;
  final Color color;

  _RipplePainter({
    required this.animation,
    required this.color,
  }) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2;

    for (var i = 0; i < 3; i++) {
      final phase = (animation.value + i / 3) % 1.0;
      final radius = maxRadius * phase;
      final paint = Paint()
        ..color = color.withValues(alpha: (1.0 - phase) * 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_RipplePainter oldDelegate) => true;
}
