import 'dart:async';

import 'package:flutter/widgets.dart';

/// Holds something back that shows on the screen already, for as long as it can
/// be taken back.
///
/// The server has no way back from such things, and tells other people of some
/// of them. So it hears of them once the time is over, or as soon as the app
/// leaves the screen, from where it may never return.
class UndoWindow with WidgetsBindingObserver {
  UndoWindow() {
    WidgetsBinding.instance.addObserver(this);
  }

  /// As long as a message with a way back stays on the screen.
  static const time = Duration(seconds: 6);

  Timer? _timer;
  Future<void> Function()? _send;
  VoidCallback? _takeBack;

  bool get isOpen => _send != null;

  /// Has [send] done after [time], unless [undo] calls [takeBack] first. What
  /// was held back before goes at once.
  void open({
    required Future<void> Function() send,
    required VoidCallback takeBack,
  }) {
    unawaited(close());
    _send = send;
    _takeBack = takeBack;
    _timer = Timer(time, close);
  }

  void undo() {
    final takeBack = _takeBack;
    _clear();
    takeBack?.call();
  }

  /// Sends what is held back, without waiting any longer.
  Future<void> close() async {
    final send = _send;
    _clear();
    await send?.call();
  }

  void _clear() {
    _timer?.cancel();
    _timer = null;
    _send = null;
    _takeBack = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(close());
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(close());
  }
}
