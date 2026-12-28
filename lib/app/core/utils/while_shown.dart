import 'dart:async';

import 'package:flutter/widgets.dart';

/// Does something again and again for as long as the app is on the screen.
class WhileShown {
  WhileShown(this._every, this._act) {
    _lifecycle = AppLifecycleListener(onShow: _start, onHide: _stop);
    _start();
  }

  final Duration _every;
  final Future<void> Function() _act;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  void _start() {
    _timer ??= Timer.periodic(_every, (_) => unawaited(_act()));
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
