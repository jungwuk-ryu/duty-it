import 'dart:async';

import 'package:duty_it/app/core/utils/while_shown.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/services/wake/wake_reporter.dart';
import 'package:flutter/widgets.dart';

/// Keeps an eye on the phone that rings for this device, for as long as a
/// sheet about its alarms is open. What is changed here, it takes in a while
/// later.
mixin RingerLook<T extends StatefulWidget> on State<T> {
  WhileShown? _looks;

  @override
  void initState() {
    super.initState();
    if (WakeKeeper.current?.standing != WakeStanding.timesOnly) return;
    if (WakeReporter.current case final reporter?) {
      unawaited(reporter.look());
      _looks = WhileShown(const Duration(seconds: 10), () {
        // One under another sheet leaves it to that.
        if (ModalRoute.isCurrentOf(context) ?? true) reporter.look();
      });
    }
  }

  @override
  void dispose() {
    _looks?.dispose();
    super.dispose();
  }
}
