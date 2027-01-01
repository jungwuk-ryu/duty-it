import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// What keeps an alert from the user: the device lets no notifications through,
/// or push is turned off in the app's settings.
enum AlertBarrier { device, app }

/// An alert only reaches the user with notifications allowed on the device
/// and push turned on in the app's settings.
abstract final class AlertReach {
  /// Asks for notifications, and tells what still stands in the way then.
  static Future<AlertBarrier?> barrier({
    required Future<PermissionStatus> Function() requestPermission,
    required bool Function() pushTurnedOff,
  }) async {
    PermissionStatus permission;
    try {
      permission = await requestPermission();
    } catch (_) {
      permission = PermissionStatus.denied;
    }
    if (!permission.isGranted && !permission.isProvisional) {
      return AlertBarrier.device;
    }
    return pushTurnedOff() ? AlertBarrier.app : null;
  }

  /// Asks for notifications once an alert is on, then says what still keeps
  /// it from the user, or [reached] when nothing does.
  static Future<void> confirm({
    required String reached,
    required Future<PermissionStatus> Function() requestPermission,
    required bool Function() pushTurnedOff,
    required void Function(String message, {Widget? mainButton}) showMessage,
  }) async {
    final barrier = await AlertReach.barrier(
      requestPermission: requestPermission,
      pushTurnedOff: pushTurnedOff,
    );
    switch (barrier) {
      case AlertBarrier.device:
        showMessage('알림을 켰어요. 기기 설정에서 듀잇 알림을 허용해 주세요.');
      case AlertBarrier.app:
        showMessage(
          '알림을 켰어요. 앱 설정에서 푸시 알림도 켜 주세요.',
          mainButton: SnackAction(
            label: '설정',
            onTap: () {
              if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
              Get.toNamed(Routes.NOTIFICATION_SETTINGS);
            },
          ),
        );
      case null:
        showMessage(reached);
    }
  }

  /// Whether push is turned off in the app's own settings.
  static bool appPushTurnedOff() {
    if (!Get.isRegistered<AuthService>()) return false;
    return Get.find<AuthService>().appUser?.alarmSettings.push == false;
  }
}
