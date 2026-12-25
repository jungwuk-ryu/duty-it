import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// An alert only reaches the user with notifications allowed on the device
/// and push turned on in the app's settings.
abstract final class AlertReach {
  /// Asks for notifications once an alert is on, then says what still keeps
  /// it from the user, or [reached] when nothing does.
  static Future<void> confirm({
    required String reached,
    required Future<PermissionStatus> Function() requestPermission,
    required bool Function() pushTurnedOff,
    required void Function(String message, {Widget? mainButton}) showMessage,
  }) async {
    PermissionStatus permission;
    try {
      permission = await requestPermission();
    } catch (_) {
      permission = PermissionStatus.denied;
    }
    if (!permission.isGranted && !permission.isProvisional) {
      showMessage('알림을 켰어요. 기기 설정에서 듀잇 알림을 허용해 주세요.');
      return;
    }
    if (pushTurnedOff()) {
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
      return;
    }
    showMessage(reached);
  }

  /// Whether push is turned off in the app's own settings.
  static bool appPushTurnedOff() {
    if (!Get.isRegistered<AuthService>()) return false;
    return Get.find<AuthService>().appUser?.alarmSettings.push == false;
  }
}
