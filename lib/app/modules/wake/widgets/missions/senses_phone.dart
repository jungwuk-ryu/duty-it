import 'dart:async';

import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:flutter/widgets.dart';

/// Has the phone notice something for as long as the mission is there.
mixin SensesPhone<W extends StatefulWidget> on State<W> {
  WakePhone get phone;

  /// `light`, `motion` or `code`.
  String get sense;
  String? get known => null;

  void onValue(Object value);

  /// The phone has none for it, or may not use it.
  void onMissing();

  /// Whether the phone has answered that it does.
  bool isSensing = false;

  @override
  void initState() {
    super.initState();
    phone.onSense = _hear;
    unawaited(_start());
  }

  Future<void> _start() async {
    final works = await phone.sense(sense, known: known);
    if (!mounted) {
      if (works) unawaited(phone.sense(null));
      return;
    }
    if (works) {
      setState(() => isSensing = true);
    } else {
      onMissing();
    }
  }

  void _hear(String kind, Object value) {
    if (mounted && kind == sense) onValue(value);
  }

  @override
  void dispose() {
    if (phone.onSense == _hear) phone.onSense = null;
    unawaited(phone.sense(null));
    super.dispose();
  }
}
