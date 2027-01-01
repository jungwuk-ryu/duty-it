import 'dart:async';

import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:flutter/widgets.dart';

/// What rings on this phone right now, and what became of those that rang. It
/// is there from the first moment of the app on, whoever is signed in and
/// whatever can be read: an alarm waits for none of it.
class WakeWatch with WidgetsBindingObserver {
  WakeWatch(this.phone, {this._now = DateTime.now});

  /// The one of the app. Sign-ins come and go under it.
  static WakeWatch app = WakeWatch(WakePhone());

  final WakePhone phone;
  final DateTime Function() _now;

  final ringing = ValueNotifier<WakeRinging?>(null);

  /// The last one at the end.
  final records = ValueNotifier<List<WakeRecord>>(const []);

  Timer? _end;
  Future<void>? _look;
  int _looks = 0;

  void start() {
    phone
      ..onChanged = look
      ..listen();
    WidgetsBinding.instance.addObserver(this);
    unawaited(look());
  }

  void stop() {
    phone.onChanged = null;
    WidgetsBinding.instance.removeObserver(this);
    _end?.cancel();
    _look = null;
    _looks++;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(look());
  }

  /// Done once it is known what rings, whoever asked last.
  Future<void> look() => _look = _lookFor(++_looks);

  Future<void> _lookFor(int turn) async {
    final (now, before) = await (phone.ringing(), phone.records()).wait;
    // Another look began since, and knows better.
    if (turn != _looks) return _look;
    records.value = before;
    ringing.value = now;
    _end?.cancel();
    if (now == null) return;
    // Nobody tells when the last one has rung for long enough.
    final left = now.call.endsAt.difference(_now());
    const moment = Duration(seconds: 1);
    _end = Timer(left > moment ? left : moment, look);
  }
}
