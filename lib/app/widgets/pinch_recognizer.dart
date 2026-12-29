import 'dart:math' as math;

import 'package:flutter/gestures.dart';

/// Two fingers that move apart or together. One finger is left to whoever
/// else wants it, so that a page still turns and scrolls.
class PinchRecognizer extends OneSequenceGestureRecognizer {
  /// Fingers side by side would make a leap of every little move.
  static const _leastApart = 48.0;

  /// With the place between the fingers, on the screen.
  void Function(Offset between)? onStart;

  /// With how far they are apart by now, one being where they started.
  void Function(double ratio)? onUpdate;
  void Function()? onEnd;

  final _fingers = <int, Offset>{};

  /// How far they were apart at first, null while there are not two of them.
  double? _apart;

  double get _distance => math.max(
    (_fingers.values.first - _fingers.values.last).distance,
    _leastApart,
  );

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_apart != null) return;
    super.addAllowedPointer(event);
    _fingers[event.pointer] = event.position;
    if (_fingers.length < 2) return;
    // Before anything else takes one of the two for its own.
    resolve(GestureDisposition.accepted);
    _apart = _distance;
    onStart?.call((_fingers.values.first + _fingers.values.last) / 2);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent && _fingers.containsKey(event.pointer)) {
      _fingers[event.pointer] = event.position;
      if (_apart case final apart?) onUpdate?.call(_distance / apart);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _letGo(event.pointer);
    }
  }

  /// Something else has taken the finger.
  @override
  void rejectGesture(int pointer) => _letGo(pointer);

  void _letGo(int pointer) {
    final wasOurs = _fingers.remove(pointer) != null;
    stopTrackingPointer(pointer);
    if (!wasOurs || _apart == null) return;
    _apart = null;
    onEnd?.call();
  }

  @override
  void didStopTrackingLastPointer(int pointer) =>
      resolve(GestureDisposition.rejected);

  @override
  String get debugDescription => 'pinch';
}
