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
      if (velocity < -100 || _leftController.value < 0.5) {
        _leftController.reverse();
      } else {
        _leftController.forward();
      }
      return;
    }

    if (_rightController.value > 0 && _leftController.value <= 0) {
      if (velocity > 100 || _rightController.value < 0.5) {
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

    return Stack(
      children: [
        AnimatedBuilder(
          animation: Listenable.merge([_leftController, _rightController]),
          builder: (context, _) {
            final leftValue = _leftController.value;
            final rightValue = _rightController.value;
            final bodyOffset = leftValue * widget.leftSidebarWidth -
                rightValue * widget.rightSidebarWidth;

            final leftSidebarOffset =
                (leftValue - 1.0) * widget.leftSidebarWidth;
            final rightSidebarOffset =
                (rightValue - 1.0) * widget.rightSidebarWidth;

            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                if (leftValue > 0)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: leftSidebarOffset,
                    width: widget.leftSidebarWidth,
                    child: widget.leftSidebar,
                  ),
                if (rightValue > 0)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: rightSidebarOffset,
                    width: widget.rightSidebarWidth,
                    child: widget.rightSidebar,
                  ),
                Positioned.fill(
                  child: GestureDetector(
                    onTap: closeAll,
                    behavior: HitTestBehavior.translucent,
                    child: Container(
                      color: Colors.black.withValues(
                        alpha: (leftValue + rightValue).clamp(0.0, 1.0) * 0.4,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: bodyOffset,
                  right: -bodyOffset,
                  child: Container(
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      boxShadow: (leftValue > 0 || rightValue > 0)
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 16.0 * (leftValue + rightValue),
                              ),
                            ]
                          : null,
                    ),
                    child: widget.body,
                  ),
                ),
              ],
            );
          },
        ),
        Positioned.fill(
          child: GestureDetector(
            onHorizontalDragStart: _onHorizontalDragStart,
            onHorizontalDragUpdate: _onHorizontalDragUpdate,
            onHorizontalDragEnd: _onHorizontalDragEnd,
            behavior: HitTestBehavior.translucent,
            child: const SizedBox.expand(),
          ),
        ),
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
      ],
    );
  }
}
