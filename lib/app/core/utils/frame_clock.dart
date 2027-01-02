import 'dart:async';

import 'package:flutter/scheduler.dart';

/// Ticks sixty times a second for as long as it runs. A [Ticker] would have a
/// fast display draw the whole screen twice as often, which warms the phone
/// for nothing.
class FrameClock {
  FrameClock(this._onTick);

  /// Is told how many sixtieths of a second went by.
  final void Function(int sixtieths) _onTick;

  static const _sixtieth = 1 / 60;

  /// Longer than a frame of a fast display, and shorter than one of a usual
  /// one: the next frame after it is the one to draw.
  static const _pause = Duration(milliseconds: 10);

  /// Who was away for longer does not see it all at once.
  static const _most = 3;

  int? _frame;
  Timer? _timer;
  Duration? _last;
  double _due = 0;

  bool get isRunning => _frame != null || _timer != null;

  void start() {
    if (isRunning) return;
    _last = null;
    _due = 0;
    _ask();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    if (_frame case final frame?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(frame);
    }
    _frame = null;
  }

  void _ask() {
    _timer = null;
    _frame = SchedulerBinding.instance.scheduleFrameCallback(_tick);
  }

  void _tick(Duration now) {
    _frame = null;
    _timer = Timer(_pause, _ask);
    final last = _last;
    _last = now;
    if (last == null) return _onTick(1);
    _due += (now - last).inMicroseconds / 1e6 / _sixtieth;
    // A frame may come a hair early.
    final ready = (_due + .2).floor();
    if (ready < 1) return;
    _due -= ready;
    _onTick(ready > _most ? _most : ready);
  }
}
