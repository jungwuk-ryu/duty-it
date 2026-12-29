import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/wake/wake_reporter.dart';
import 'package:get/get.dart';

/// A push that shows nothing. It has the app look now at what it would find by
/// itself the next time it opens.
abstract final class SilentPush {
  /// Returns whether [data] came with one.
  static bool receive(Map<String, dynamic> data) {
    switch (data['type']) {
      case 'sync':
        unawaited(DutySyncService.current?.sync());
        unawaited(DiaryVault.current?.refresh());
      case 'device_signed_out':
        // The answer to signing in again ends the sign-in, if that is so.
        if (Get.isRegistered<ApiClient>()) {
          unawaited(Get.find<ApiClient>().loginAndRefreshToken());
        }
      case 'diary_locked':
        unawaited(DiaryVault.current?.heardOfLock());
      case 'awake':
        unawaited(WakeReporter.current?.look());
      default:
        return false;
    }
    return true;
  }
}
