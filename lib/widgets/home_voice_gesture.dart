import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Observes home taps without entering the gesture arena: buttons, scrolling,
/// sliders and TalkBack's semantic activation retain their normal behaviour.
class HomeVoiceGesture extends StatefulWidget {
  final Widget child;
  final VoidCallback onActivate;
  const HomeVoiceGesture({
    super.key,
    required this.child,
    required this.onActivate,
  });

  @override
  State<HomeVoiceGesture> createState() => _HomeVoiceGestureState();
}

class _HomeVoiceGestureState extends State<HomeVoiceGesture> {
  int? _pointer;
  Offset? _downPosition;
  Duration? _downAt;
  Offset? _previousPosition;
  Duration? _previousAt;

  void _clear() {
    _pointer = null;
    _downPosition = null;
    _downAt = null;
    _previousPosition = null;
    _previousAt = null;
  }

  void _down(PointerDownEvent event) {
    if (_pointer != null) {
      _clear(); // Multiple fingers are not a double tap.
      return;
    }
    _pointer = event.pointer;
    _downPosition = event.position;
    _downAt = event.timeStamp;
  }

  void _move(PointerMoveEvent event) {
    if (_pointer == event.pointer &&
        _downPosition != null &&
        (event.position - _downPosition!).distance > kTouchSlop) {
      _downPosition = null; // A scroll/drag must never activate the microphone.
      _previousAt = null;
    }
  }

  void _up(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    final downAt = _downAt;
    final position = _downPosition;
    _pointer = null;
    _downAt = null;
    _downPosition = null;
    if (position == null ||
        downAt == null ||
        event.timeStamp - downAt > kDoubleTapTimeout) {
      _previousAt = null;
      return;
    }
    final previous = _previousAt;
    final delta = previous == null ? null : event.timeStamp - previous;
    if (delta != null &&
        delta >= kDoubleTapMinTime &&
        delta <= kDoubleTapTimeout &&
        _previousPosition != null &&
        (position - _previousPosition!).distance <= kDoubleTapSlop) {
      _clear();
      widget.onActivate();
    } else {
      _previousAt = event.timeStamp;
      _previousPosition = position;
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: (_) => _clear(),
    child: widget.child,
  );
}
