import 'dart:async';

import 'package:flutter/widgets.dart';

/// Does something again and again for as long as the app is on the screen.
///
/// It also moves a picture that changes a few times a second: a [Ticker] would
/// have the whole screen drawn anew at every frame of the display in between.
class WhileShown {
  WhileShown(this._every, this._act) {
    _lifecycle = AppLifecycleListener(onShow: _start, onHide: _stop);
    _start();
  }

  final Duration _every;
  final void Function() _act;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  void _start() {
    _timer ??= Timer.periodic(_every, (_) => _act());
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _stop();
    _lifecycle.dispose();
  }
}
