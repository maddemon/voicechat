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

  static double _easeInCubic(double t) => t * t * t;

  late AnimationController _leftController;
  late AnimationController _rightController;

  int _selectedSidebarSegment = 0; // 0=聊天, 1=文档
  bool _isDragging = false;
  double _dragStartX = 0.0;
  double _leftDragStartValue = 0.0;
  double _rightDragStartValue = 0.0;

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
    _animateLeftTo(1.0, duration: widget.animationDuration);
  }

  void closeLeftSidebar() {
    _animateLeftTo(0.0, duration: widget.reverseDuration);
  }

  void openRightSidebar() {
    if (!widget.enableRightSidebar) return;
    _leftController.reverse();
    _animateRightTo(1.0, duration: widget.animationDuration);
  }

  void closeRightSidebar() {
    _animateRightTo(0.0, duration: widget.reverseDuration);
  }

  void closeAll() {
    _animateLeftTo(0.0, duration: widget.reverseDuration);
    if (widget.enableRightSidebar) {
      _animateRightTo(0.0, duration: widget.reverseDuration);
    }
  }

  void _animateLeftTo(double target, {required Duration duration}) {
    final remaining = (target - _leftController.value).abs();
    if (remaining <= 0.001) return;
    final adjustedMs = (duration.inMilliseconds * remaining).round();
    _leftController.animateTo(
      target,
      duration:
          Duration(milliseconds: adjustedMs.clamp(50, duration.inMilliseconds)),
      curve: Curves.easeOutCubic,
    );
  }

  void _animateRightTo(double target, {required Duration duration}) {
    if (!widget.enableRightSidebar) return;
    final remaining = (target - _rightController.value).abs();
    if (remaining <= 0.001) return;
    final adjustedMs = (duration.inMilliseconds * remaining).round();
    _rightController.animateTo(
      target,
      duration:
          Duration(milliseconds: adjustedMs.clamp(50, duration.inMilliseconds)),
      curve: Curves.easeOutCubic,
    );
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
        _animateLeftTo(0.0, duration: widget.reverseDuration);
      } else {
        _animateLeftTo(1.0, duration: widget.animationDuration);
      }
      return;
    }

    if (widget.enableRightSidebar && _rightController.value > 0) {
      if (velocity > 50 || _rightController.value < _commitThreshold) {
        _animateRightTo(0.0, duration: widget.reverseDuration);
      } else {
        _animateRightTo(1.0, duration: widget.animationDuration);
      }
      return;
    }

    _animateLeftTo(0.0, duration: widget.reverseDuration);
    if (widget.enableRightSidebar) {
      _animateRightTo(0.0, duration: widget.reverseDuration);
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
        return (entry.target as ScrollableState).widget.axis == Axis.horizontal;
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
    final isLight = Theme.of(context).brightness == Brightness.light;
    final overlayColor = isLight ? Colors.white : Colors.black;

    return Stack(
      clipBehavior: Clip.antiAlias,
      children: [
        AnimatedBuilder(
          animation: Listenable.merge([_leftController, _rightController]),
          builder: (context, _) {
            final leftProgress = _leftController.value;
            final rightProgress = _rightController.value;
            final bodyOffset = leftProgress * widget.leftSidebarWidth -
                rightProgress * widget.rightSidebarWidth;
            final total = leftProgress + rightProgress;

            return Stack(
              children: [
                Positioned(
                  left: (leftProgress - 1) * widget.leftSidebarWidth,
                  top: 0,
                  bottom: 0,
                  width: widget.leftSidebarWidth + 1,
                  child: RepaintBoundary(child: widget.leftSidebar),
                ),
                Positioned(
                  right: (rightProgress - 1) * widget.rightSidebarWidth,
                  top: 0,
                  bottom: 0,
                  width: widget.rightSidebarWidth + 1,
                  child: RepaintBoundary(child: widget.rightSidebar),
                ),
                Positioned(
                  left: bodyOffset,
                  top: 0,
                  right: -bodyOffset,
                  bottom: 0,
                  child: RepaintBoundary(child: widget.body),
                ),
                if (total > 0)
                  Positioned(
                    left: bodyOffset,
                    top: 0,
                    right: -bodyOffset,
                    bottom: 0,
                    child: RepaintBoundary(
                      child: GestureDetector(
                        onTap: closeAll,
                        behavior: HitTestBehavior.opaque,
                        child: Opacity(
                          opacity: _easeInCubic(total.clamp(0.0, 1.0)) * 0.4,
                          child: Container(
                            color: overlayColor,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                boxShadow: [
                                  BoxShadow(
                                    color: Color.fromARGB(38, 0, 0, 0),
                                    blurRadius: 16.0,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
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
              _SelectiveDragRecognizer: GestureRecognizerFactoryWithHandlers<
                  _SelectiveDragRecognizer>(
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
