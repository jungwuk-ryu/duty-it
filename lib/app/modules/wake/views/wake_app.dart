import 'dart:async';

import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/views/wake_view.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_room_view.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_watch.dart';
import 'package:flutter/material.dart';

/// All there is of the app over the lock screen of an Android phone: the page
/// of the alarm that rings. It goes when nothing rings any more.
class WakeApp extends StatefulWidget {
  const WakeApp({super.key, required this.watch, this.line});

  final WakeWatch watch;
  final WakeLine? line;

  @override
  State<WakeApp> createState() => _WakeAppState();
}

class _WakeAppState extends State<WakeApp> {
  late final _session = WakeSession(widget.watch)..addListener(_follow);

  /// Whether it is known yet if something rings.
  bool _hasLooked = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    await widget.watch.look();
    _hasLooked = true;
    _follow();
  }

  void _follow() {
    if (_hasLooked && _session.call == null) {
      unawaited(widget.watch.phone.close());
    }
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '듀잇 - Du it!',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark,
    color: WakeRoomView.ground,
    home: WakeView(
      session: _session,
      phone: widget.watch.phone,
      onClose: _session.close,
      onOpenRoster: () =>
          unawaited(widget.watch.phone.openApp('dutyit://duty')),
      line: widget.line,
    ),
  );
}
