import 'dart:async';

import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/alert_reach.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// Lets a sheet that is about alerts say what keeps them from the person. It
/// looks again once they are back from the system's settings.
mixin AlertBarrierLook<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _lifecycle;

  /// Null while nothing is known to be in the way.
  AlertBarrier? alertBarrier;

  /// Whether the system may ask for notifications as soon as it opens.
  bool get asksForAlerts => false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: lookForAlertBarrier);
    unawaited(lookForAlertBarrier(asks: asksForAlerts));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// With [asks] the system asks for notifications, unless it did before.
  Future<void> lookForAlertBarrier({bool asks = false}) async {
    final barrier = await AlertReach.barrier(
      requestPermission: () => asks
          ? Permission.notification.request()
          : Permission.notification.status,
      pushTurnedOff: AlertReach.appPushTurnedOff,
    );
    if (mounted && barrier != alertBarrier) {
      setState(() => alertBarrier = barrier);
    }
  }

  /// Leads to where what is in the way can be changed.
  Future<void> mendAlertBarrier() async {
    switch (alertBarrier) {
      case AlertBarrier.device:
        final status = await Permission.notification.request();
        if (status.isPermanentlyDenied || status.isRestricted) {
          await openAppSettings();
        }
      case AlertBarrier.app:
        await Get.toNamed<void>(Routes.NOTIFICATION_SETTINGS);
      case null:
        return;
    }
    await lookForAlertBarrier();
  }
}
