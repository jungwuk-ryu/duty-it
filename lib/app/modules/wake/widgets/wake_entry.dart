import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/account_alarms.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/services/wake/wake_reporter.dart';
import 'package:flutter/material.dart';

/// How the alarms are called among the things there are to set, and how they
/// stand at the moment.
typedef WakeEntry = ({IconData icon, String title, String note});

/// Null where the phone has no alarms of ours. To be read in an `Obx`.
WakeEntry? wakeEntry() {
  final keeper = WakeKeeper.current;
  final standing = keeper?.standing;
  if (keeper == null || standing == null) return null;
  final now = keeper.readNow();
  final next = keeper.plan.value.after(now);
  final ringer = WakeReporter.ringer;
  final isTimeOnly = standing == WakeStanding.timesOnly && ringer == null;
  return (
    icon: Icons.alarm_rounded,
    title: isTimeOnly ? '근무별 기상 시각' : '근무별 알람',
    note: switch (standing) {
      WakeStanding.timesOnly when isTimeOnly => '언제 일어나고 나설지 알려드려요',
      WakeStanding.timesOnly => _elsewhere(ringer!, now),
      WakeStanding.off => '꺼져 있어요 · 켜면 근무마다 울려요',
      WakeStanding.refused => keeper.trouble!.brief,
      WakeStanding.on when next == null => '앞으로 울릴 알람이 없어요',
      WakeStanding.on =>
        '다음은 ${DutyWords.near(next!.ringsAt, now)} '
            '${DutyWords.clockOf(next.ringsAt)}',
    },
  );
}

/// How the alarms of another phone stand, as that told the account.
String _elsewhere(AccountPhone ringer, DateTime now) {
  if (ringer.isSilent) return '폰에서 알람 권한이 꺼져 있어요';
  if (!ringer.isUpToDate) return '폰에서 듀잇을 열면 바뀐 알람이 들어가요';
  final next = WakeReporter.current?.account.value
      ?.after(now.seoulInstant)
      .firstOrNull;
  if (next == null) return '앞으로 울릴 알람이 없어요';
  final at = next.ringsAt.seoulWallTime;
  return '다음은 ${DutyWords.near(at, now)} ${DutyWords.clockOf(at)} · '
      '${ringer.name}';
}
