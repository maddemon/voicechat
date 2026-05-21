import 'package:flutter/material.dart';

enum SidebarState { closed, leftOpen, rightOpen }

class DualSidebarScaffold extends StatefulWidget {
  final Widget body;
  final Widget leftSidebar;
  final Widget rightSidebar;
  final double leftSidebarWidth;
  final double rightSidebarWidth;
  final Duration animationDuration;
  final Widget? floatingActionButton;

  const DualSidebarScaffold({
    super.key,
    required this.body,
    required this.leftSidebar,
    required this.rightSidebar,
    this.leftSidebarWidth = 280.0,
    this.rightSidebarWidth = 280.0,
    this.animationDuration = const Duration(milliseconds: 280),
    this.floatingActionButton,
  });

  @override
  State<DualSidebarScaffold> createState() => DualSidebarScaffoldState();
}

class DualSidebarScaffoldState extends State<DualSidebarScaffold>
    with TickerProviderStateMixin {
  late AnimationController _leftController;
  late AnimationController _rightController;

  double _dragStartX = 0.0;
  double _leftDragStartValue = 0.0;
  double _rightDragStartValue = 0.0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _leftController = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    );
    _rightController = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    );
  }

  @override
  void dispose() {
    _leftController.dispose();
    _rightController.dispose();
    super.dispose();
  }

  SidebarState get currentState {
    if (_leftController.value > 0.5) return SidebarState.leftOpen;
    if (_rightController.value > 0.5) return SidebarState.rightOpen;
    return SidebarState.closed;
  }

  bool get isLeftOpen => _leftController.value > 0.5;
  bool get isRightOpen => _rightController.value > 0.5;

  void openLeftSidebar() {
    _rightController.reverse();
    _leftController.forward();
  }

  void closeLeftSidebar() {
    _leftController.reverse();
  }

  void openRightSidebar() {
    _leftController.reverse();
    _rightController.forward();
  }

  void closeRightSidebar() {
    _rightController.reverse();
  }

  void closeAll() {
    _leftController.reverse();
    _rightController.reverse();
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    _isDragging = true;
    _dragStartX = details.globalPosition.dx;
    _leftDragStartValue = _leftController.value;
    _rightDragStartValue = _rightController.value;
    _leftController.stop();
    _rightController.stop();
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!_isDragging) return;

    final dx = details.globalPosition.dx - _dragStartX;

    if (_leftDragStartValue > 0) {
      final newValue =
          (_leftDragStartValue + dx / widget.leftSidebarWidth).clamp(0.0, 1.0);
      _leftController.value = newValue;
      return;
    }

    if (_rightDragStartValue > 0) {
      final newValue = (_rightDragStartValue - dx / widget.rightSidebarWidth)
          .clamp(0.0, 1.0);
      _rightController.value = newValue;
      return;
    }

    if (dx > 0) {
      final newValue = (dx / widget.leftSidebarWidth).clamp(0.0, 1.0);
      _leftController.value = newValue;
    } else {
      final newValue = (-dx / widget.rightSidebarWidth).clamp(0.0, 1.0);
      _rightController.value = newValue;
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;

    final velocity = details.primaryVelocity ?? 0.0;

    if (_leftController.value > 0 && _rightController.value <= 0) {
      if (velocity < -50 || _leftController.value < 0.5) {
        _leftController.reverse();
      } else {
        _leftController.forward();
      }
      return;
    }

    if (_rightController.value > 0 && _leftController.value <= 0) {
      if (velocity > 50 || _rightController.value < 0.5) {
        _rightController.reverse();
      } else {
        _rightController.forward();
      }
      return;
    }

    _leftController.reverse();
    _rightController.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // Z-order (bottom to top):
    //   Scrim → LeftSidebar → RightSidebar → Body → FAB → GestureDetector
    // The scrim must be BELOW the sidebars so sidebar taps are not intercepted.
    // The body must be ABOVE the scrim so body taps go to body first, then
    // only unhandled taps (on body background) fall through to close the sidebar.
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        // Layer 1: Scrim overlay (bottom-most)
        // Lightweight ColoredBox instead of Container.
        // Positioned beneath sidebars and body so that taps on
        // interactive elements are not blocked.
        AnimatedBuilder(
          animation: Listenable.merge([_leftController, _rightController]),
          builder: (context, _) {
            final total = _leftController.value + _rightController.value;
            if (total <= 0) return const SizedBox.shrink();
            return Positioned.fill(
              child: GestureDetector(
                onTap: closeAll,
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: total.clamp(0.0, 1.0) * 0.4,
                  ),
                ),
              ),
            );
          },
        ),

        // Layer 2: Left sidebar
        // Fixed Positioned off-screen + Transform.translate + Transform.scale
        // The scale creates a subtle zoom effect (97% → 100%) as it slides in.
        AnimatedBuilder(
          animation: _leftController,
          builder: (context, _) {
            if (_leftController.value <= 0) return const SizedBox.shrink();
            final scaleX = 0.97 + 0.03 * _leftController.value;
            return Positioned(
              left: -widget.leftSidebarWidth,
              top: 0,
              bottom: 0,
              width: widget.leftSidebarWidth,
              child: Transform.scale(
                scaleX: scaleX,
                alignment: Alignment.centerRight,
                child: Transform.translate(
                  offset: Offset(
                      _leftController.value * widget.leftSidebarWidth, 0),
                  child: widget.leftSidebar,
                ),
              ),
            );
          },
        ),

        // Layer 3: Right sidebar
        AnimatedBuilder(
          animation: _rightController,
          builder: (context, _) {
            if (_rightController.value <= 0) return const SizedBox.shrink();
            final scaleX = 0.97 + 0.03 * _rightController.value;
            return Positioned(
              right: -widget.rightSidebarWidth,
              top: 0,
              bottom: 0,
              width: widget.rightSidebarWidth,
              child: Transform.scale(
                scaleX: scaleX,
                alignment: Alignment.centerLeft,
                child: Transform.translate(
                  offset: Offset(
                      -_rightController.value * widget.rightSidebarWidth, 0),
                  child: widget.rightSidebar,
                ),
              ),
            );
          },
        ),

        // Layer 4: Main body (above scrim and sidebars)
        // Uses Transform.translate to avoid layout recalculation
        // on every animation frame.
        // Positioned.fill keeps the widget tree stable; only the
        // paint transform changes during animation.
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([_leftController, _rightController]),
            builder: (context, _) {
              final bodyOffset =
                  _leftController.value * widget.leftSidebarWidth -
                      _rightController.value * widget.rightSidebarWidth;
              final hasShadow =
                  _leftController.value > 0 || _rightController.value > 0;
              return Transform.translate(
                offset: Offset(bodyOffset, 0),
                child: Container(
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    boxShadow: hasShadow
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 16.0,
                            ),
                          ]
                        : null,
                  ),
                  child: widget.body,
                ),
              );
            },
          ),
        ),

        // Layer 5: FAB (above body)
        AnimatedBuilder(
          animation: Listenable.merge([_leftController, _rightController]),
          builder: (context, _) {
            if (widget.floatingActionButton == null) {
              return const SizedBox.shrink();
            }
            final leftShift = _leftController.value * widget.leftSidebarWidth;
            final rightShift =
                _rightController.value * widget.rightSidebarWidth;
            return Positioned(
              right: 16.0 - rightShift + leftShift,
              bottom: 16.0,
              child: widget.floatingActionButton!,
            );
          },
        ),

        // Layer 6: Gesture detector (top-most, never rebuilds)
        Positioned.fill(
          child: GestureDetector(
            onHorizontalDragStart: _onHorizontalDragStart,
            onHorizontalDragUpdate: _onHorizontalDragUpdate,
            onHorizontalDragEnd: _onHorizontalDragEnd,
            behavior: HitTestBehavior.translucent,
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}
