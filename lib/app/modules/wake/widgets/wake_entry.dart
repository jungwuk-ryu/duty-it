import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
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
  return (
    icon: Icons.alarm_rounded,
    title: standing == WakeStanding.timesOnly ? '근무별 기상 시각' : '근무별 알람',
    note: switch (standing) {
      WakeStanding.timesOnly => '언제 일어나고 나설지 알려드려요',
      WakeStanding.off => '근무마다 일어날 시각에 울려요',
      WakeStanding.refused => keeper.trouble!.brief,
      WakeStanding.on when next == null => '앞으로 울릴 알람이 없어요',
      WakeStanding.on =>
        '다음은 ${DutyWords.near(next!.ringsAt, now)} '
            '${DutyWords.clockOf(next.ringsAt)}',
    },
  );
}
