import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';

enum SidebarState { closed, leftOpen, rightOpen }

class DualSidebarScaffold extends StatefulWidget {
  final Widget body;
  final Widget leftSidebar;
  final Widget rightSidebar;
  final double leftSidebarWidth;
  final double rightSidebarWidth;
  final Duration animationDuration;
  final Duration reverseDuration;
  final Widget? floatingActionButton;
  final bool enableRightSidebar;
  final bool swipeEnabled;

  const DualSidebarScaffold({
    super.key,
    required this.body,
    required this.leftSidebar,
    required this.rightSidebar,
    this.leftSidebarWidth = 280.0,
    this.rightSidebarWidth = 280.0,
    this.animationDuration = const Duration(milliseconds: 280),
    this.reverseDuration = const Duration(milliseconds: 150),
    this.floatingActionButton,
    this.enableRightSidebar = true,
    this.swipeEnabled = true,
  });

  @override
  State<DualSidebarScaffold> createState() => DualSidebarScaffoldState();
}

class DualSidebarScaffoldState extends State<DualSidebarScaffold>
    with TickerProviderStateMixin {
  static const double _dragSensitivity = 1.0;
  static const double _commitThreshold = 0.3;

  late AnimationController _leftController;
  late AnimationController _rightController;

  int _selectedSidebarSegment = 0; // 0=聊天, 1=文档

  double _dragStartX = 0.0;
  double _leftDragStartValue = 0.0;
  double _rightDragStartValue = 0.0;
  bool _isDragging = false;

  int get selectedSidebarSegment => _selectedSidebarSegment;
  set selectedSidebarSegment(int value) {
    if (_selectedSidebarSegment != value) {
      _selectedSidebarSegment = value;
      _notifySidebarChanged();
    }
  }

  VoidCallback? _sidebarChangeListener;

  void setSidebarChangeListener(VoidCallback? listener) {
    _sidebarChangeListener = listener;
  }

  void _notifySidebarChanged() {
    _sidebarChangeListener?.call();
  }

  @override
  void initState() {
    super.initState();
    _leftController = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
      reverseDuration: widget.reverseDuration,
    );
    _rightController = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
      reverseDuration: widget.reverseDuration,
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
    if (!widget.enableRightSidebar) return;
    _leftController.reverse();
    _rightController.forward();
  }

  void closeRightSidebar() {
    _rightController.reverse();
  }

  void closeAll() {
    _leftController.reverse();
    if (widget.enableRightSidebar) {
      _rightController.reverse();
    }
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    final isLeftClosed = _leftController.value <= 0;
    final isRightClosed = _rightController.value <= 0;

    if (isLeftClosed && isRightClosed && !widget.swipeEnabled) {
      _isDragging = false;
      return;
    }

    _isDragging = true;
    _dragStartX = details.globalPosition.dx;
    _leftDragStartValue = _leftController.value;
    _rightDragStartValue = _rightController.value;
    _leftController.stop();
    if (widget.enableRightSidebar) {
      _rightController.stop();
    }
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!_isDragging) return;

    final dx = details.globalPosition.dx - _dragStartX;

    if (_leftDragStartValue > 0) {
      final newValue = (_leftDragStartValue +
              dx / widget.leftSidebarWidth * _dragSensitivity)
          .clamp(0.0, 1.0);
      _leftController.value = newValue;
      return;
    }

    if (widget.enableRightSidebar && _rightDragStartValue > 0) {
      final newValue = (_rightDragStartValue -
              dx / widget.rightSidebarWidth * _dragSensitivity)
          .clamp(0.0, 1.0);
      _rightController.value = newValue;
      return;
    }

    if (dx > 0) {
      final newValue =
          (dx / widget.leftSidebarWidth * _dragSensitivity).clamp(0.0, 1.0);
      _leftController.value = newValue;
    } else if (widget.enableRightSidebar) {
      final newValue =
          (-dx / widget.rightSidebarWidth * _dragSensitivity).clamp(0.0, 1.0);
      _rightController.value = newValue;
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;

    final velocity = details.primaryVelocity ?? 0.0;

    if (_leftController.value > 0) {
      if (velocity < -50 || _leftController.value < _commitThreshold) {
        _leftController.reverse();
      } else {
        _leftController.forward();
      }
      return;
    }

    if (widget.enableRightSidebar && _rightController.value > 0) {
      if (velocity > 50 || _rightController.value < _commitThreshold) {
        _rightController.reverse();
      } else {
        _rightController.forward();
      }
      return;
    }

    _leftController.reverse();
    if (widget.enableRightSidebar) {
      _rightController.reverse();
    }
  }

  static bool _isConflictingWidget(PointerDownEvent event) {
    final hitResult = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      hitResult,
      event.position,
      event.viewId,
    );
    return hitResult.path.any((entry) {
      if (entry.target is ScrollableState) {
        return (entry.target as ScrollableState).widget.axis ==
            Axis.horizontal;
      }
      final typeName = entry.target.runtimeType.toString();
      if (typeName == '_RenderSlider' ||
          typeName == '_RenderCupertinoSlider' ||
          typeName == '_RenderRangeSlider') {
        return true;
      }
      return false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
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

        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([_leftController, _rightController]),
            builder: (context, _) {
              final bodyOffset =
                  _leftController.value * widget.leftSidebarWidth -
                      _rightController.value * widget.rightSidebarWidth;
              return Transform.translate(
                offset: Offset(bodyOffset, 0),
                child: widget.body,
              );
            },
          ),
        ),

        AnimatedBuilder(
          animation: Listenable.merge([_leftController, _rightController]),
          builder: (context, _) {
            final total = _leftController.value + _rightController.value;
            if (total <= 0) return const SizedBox.shrink();
            final leftOffset = _leftController.value * widget.leftSidebarWidth;
            final rightOffset =
                _rightController.value * widget.rightSidebarWidth;
            return Positioned(
              left: leftOffset,
              right: rightOffset,
              top: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 16.0,
                    ),
                  ],
                ),
                child: const SizedBox.expand(),
              ),
            );
          },
        ),

        AnimatedBuilder(
          animation: Listenable.merge([_leftController, _rightController]),
          builder: (context, _) {
            final total = _leftController.value + _rightController.value;
            if (total <= 0) return const SizedBox.shrink();
            final leftInset = _leftController.value * widget.leftSidebarWidth;
            final rightInset =
                _rightController.value * widget.rightSidebarWidth;
            return Positioned(
              left: leftInset,
              right: rightInset,
              top: 0,
              bottom: 0,
              child: GestureDetector(
                onTap: closeAll,
                behavior: HitTestBehavior.opaque,
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: total.clamp(0.0, 1.0) * 0.4,
                  ),
                ),
              ),
            );
          },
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

        Positioned.fill(
          child: RawGestureDetector(
            gestures: {
              _SelectiveDragRecognizer:
                  GestureRecognizerFactoryWithHandlers<_SelectiveDragRecognizer>(
                () => _SelectiveDragRecognizer(
                  debugOwner: this,
                ),
                (recognizer) {
                  recognizer
                    ..onStart = _onHorizontalDragStart
                    ..onUpdate = _onHorizontalDragUpdate
                    ..onEnd = _onHorizontalDragEnd;
                },
              ),
            },
            behavior: HitTestBehavior.translucent,
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}

class _SelectiveDragRecognizer extends HorizontalDragGestureRecognizer {
  _SelectiveDragRecognizer({super.debugOwner});

  @override
  void addPointer(PointerDownEvent event) {
    if (DualSidebarScaffoldState._isConflictingWidget(event)) {
      return;
    }
    super.addPointer(event);
  }
}
