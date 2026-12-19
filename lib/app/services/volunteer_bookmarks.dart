import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:get/get.dart';

/// Saves or unsaves a volunteer program from any screen that shows it.
abstract final class VolunteerBookmarks {
  // The list, the program's page and its menu can all toggle one program.
  static final Set<int> _pending = {};

  /// Flips [programRx]'s bookmark at once and settles it on the server's
  /// answer, which then reaches every other copy of the program.
  static Future<void> toggle(
    Rx<VolunteerProgram> programRx, {
    FirebaseAnalytics? analytics,
  }) async {
    if (!Get.find<AuthService>().isLoggined()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }
    final program = programRx.value;
    if (!_pending.add(program.id)) return;
    try {
      programRx.value = program.copyWith(isBookmarked: !program.isBookmarked);
      final result = await Get.find<ApiClient>().toggleVolunteerBookmark(
        program.id,
      );
      if (result is RequestSuccess<bool>) {
        programRx.value = programRx.value.copyWith(isBookmarked: result.data);
        BookmarkSync.volunteer(program.id, result.data);
        unawaited(
          (analytics ?? FirebaseAnalytics.instance)
              .logEvent(
                name: result.data
                    ? 'volunteer_bookmark'
                    : 'volunteer_unbookmark',
                parameters: {'program_id': program.id.toString()},
              )
              .catchError((_) {}),
        );
        return;
      }
      programRx.value = programRx.value.copyWith(
        isBookmarked: program.isBookmarked,
      );
      AppUtils.showSnackBar(
        (result as RequestFail).serverFail?.message ?? '북마크를 수정하지 못했어요.',
      );
    } finally {
      _pending.remove(program.id);
    }
  }
}
