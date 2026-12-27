import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/duty/duty_meeting.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/server_outage.dart';
import 'package:flutter/material.dart';

/// How saving is told of. Someone on a tablet reads it too, so nothing here
/// says "phone".
abstract final class DutySyncWords {
  /// How the roster stands, in a line.
  static String status(DutySyncStatus status, int unsent) => switch (status) {
    DutySyncStatus.off || DutySyncStatus.phoneOnly => '지금은 이 기기에만 있어요',
    DutySyncStatus.undecided => '합칠 근무표가 있어요',
    DutySyncStatus.saving => '저장하고 있어요',
    DutySyncStatus.saved => '모두 저장했어요',
    DutySyncStatus.waiting when unsent > 0 => '$unsent개가 저장을 기다려요',
    DutySyncStatus.waiting => '지금은 계정과 연결되지 않아요',
  };

  static IconData icon(DutySyncStatus status) => switch (status) {
    DutySyncStatus.off || DutySyncStatus.phoneOnly => Icons.cloud_off_outlined,
    DutySyncStatus.undecided => Icons.call_merge_rounded,
    DutySyncStatus.saving => Icons.cloud_upload_outlined,
    DutySyncStatus.saved => Icons.cloud_done_outlined,
    DutySyncStatus.waiting => Icons.cloud_off_outlined,
  };

  /// Why the account cannot be reached. That it is being repaired is said only
  /// where we wrote so.
  static String outage(ServerOutage outage) => !outage.isServer
      ? '오프라인'
      : outage.title == null
      ? '서버 연결 안 됨'
      : '서버 복구 중';

  static String outageTitle(ServerOutage outage) => !outage.isServer
      ? '인터넷이 끊겼어요'
      : outage.title == null
      ? '듀잇 서버와 연결되지 않아요'
      : '듀잇 서버를 고치고 있어요';

  /// `오늘 03:00까지`, by Korea's clocks as [now] is.
  static String until(DateTime until, DateTime now) {
    final days = AppUtils.calendarDay(until)
        .difference(AppUtils.calendarDay(now))
        .inDays;
    final day = switch (days) {
      0 => '오늘',
      1 => '내일',
      _ => DutyWords.date(until),
    };
    return '$day ${DutyWords.clockOf(until)}까지';
  }

  /// What going on with [choice] keeps and what it leaves behind. [unsent] is
  /// how much of this phone's roster its own account has not heard of.
  static String outcome(DutyMeeting met, DutyMerge choice, int unsent) {
    final kept = !met.wasElsewhere
        ? ''
        : unsent == 0
        ? ' 이전 계정에 저장된 것은 그대로예요.'
        : ' 이전 계정에 저장하지 못한 $unsent개는 사라져요.';
    switch (choice) {
      case DutyMerge.both:
        final both = met.inConflict;
        return both.isEmpty
            ? '빈 날은 서로 채워요.'
            : '빈 날은 서로 채워요. 둘 다 있는 ${DutyWords.datesList(both)}은 '
                  '이 기기 것을 둬요.';
      case DutyMerge.phone:
        if (met.isAccountEmpty) return '이 기기에 있던 근무표를 이 계정에도 저장해요.';
        final lost = met.onlyThere.length;
        return lost == 0 ? '빠지는 날은 없어요.' : '계정에 다르게 적힌 $lost일은 빠져요.';
      case DutyMerge.account:
        return met.isAccountEmpty
            ? '빈 달력으로 시작해요.$kept'
            : '이 기기에 다르게 적힌 ${met.onlyHere.length}일은 빠져요.$kept';
    }
  }

  /// What was done, once it is.
  static String done(DutyMeeting met, DutyMerge choice) => switch (choice) {
    DutyMerge.both => '근무표를 하나로 합쳤어요',
    DutyMerge.phone when met.isAccountEmpty => '이 계정으로 가져왔어요',
    DutyMerge.phone => '이 기기 것으로 맞췄어요',
    DutyMerge.account when met.isAccountEmpty => '빈 달력으로 시작해요',
    DutyMerge.account => '계정에 있던 것으로 맞췄어요',
  };
}
