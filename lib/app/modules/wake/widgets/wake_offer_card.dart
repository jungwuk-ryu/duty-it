import 'dart:async';

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:flutter/material.dart';

/// Offers the alarms to somebody who has a roster. It goes for good once they
/// have said what they think of it.
class WakeOfferCard extends StatelessWidget {
  const WakeOfferCard({super.key});

  /// Whether nobody has decided yet, with a duty ahead to ring for.
  static bool isDue(DutyRoster roster, DateTime now) {
    final keeper = WakeKeeper.current;
    return keeper != null &&
        keeper.standing == WakeStanding.off &&
        !keeper.isSettled.value &&
        roster.shiftAfter(now) != null;
  }

  @override
  Widget build(BuildContext context) => DutyCard(
    title: '출근 알람도 맞춰 둘까요?',
    note: '근무마다 일어날 시각이 달라도 근무표대로 울려요',
    child: TwoButtons(
      quiet: '나중에',
      onQuiet: () {
        WakeKeeper.current?.waveAway();
        AppUtils.showSnackBar(
          '설정의 ‘근무별 알람’에서 언제든 맞출 수 있어요',
          duration: const Duration(seconds: 3),
        );
      },
      main: '맞추기',
      onMain: () => unawaited(WakeSheet.show(context, turnsOn: true)),
    ),
  );
}
