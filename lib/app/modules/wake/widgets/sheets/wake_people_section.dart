import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/core/wake/wake_candidate.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/help_words.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_helper_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What others have to do with my getting up: those of the same duty see that
/// I did, and somebody is to call when I do not. Nothing, where the server
/// knows nothing of it.
class WakePeopleSection extends StatelessWidget {
  const WakePeopleSection({super.key, required this.now});

  /// By the clock in Korea.
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final help = WakeHelp.current;
    if (help == null) return const SizedBox.shrink();
    final store = Get.find<DutyStore>();
    return Obx(() {
      if (!help.isOffered.value) return const SizedBox.shrink();
      final settings = store.wake.value;
      final isSignedIn = help.isSignedIn.value;
      final mates = isSignedIn && settings.wakesTogether ? _mates(help) : null;
      return Padding(
        padding: const EdgeInsets.only(top: 22),
        child: FilterSection(
          title: '사람과 같이',
          child: SettingsCard(
            child: Column(
              children: [
                if (isSignedIn) ...[
                  SettingsToggleTile(
                    icon: Icons.group_outlined,
                    title: '같이 일어나기',
                    subtitle: mates == null
                        ? '같은 근무끼리 일어났는지만 보여요'
                        : '$mates.\n일어났는지만 서로 보여요',
                    checked: settings.wakesTogether,
                    onToggle: () async => store.saveWake(
                      settings.copyWith(wakesTogether: !settings.wakesTogether),
                    ),
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: SettingsTile.textInset,
                    color: context.colors.border,
                  ),
                ],
                SettingsTile(
                  icon: Icons.call_outlined,
                  title: '깨워 줄 사람',
                  subtitle: HelpWords.of(help.helper.value),
                  trailing: const SettingsChevron(),
                  onTap: () => unawaited(WakeHelperSheet.show(context)),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  /// Who has the same duty on the next early morning, as far as it is known.
  String? _mates(WakeHelp help) {
    final alarm = WakeKeeper.current?.plan.value.nextMorning(now);
    if (alarm == null) return null;
    final names = [
      for (final it in help.candidatesAt(now))
        if (it.fit == WakeFit.sameDuty) it.name,
    ];
    if (names.isEmpty) return null;
    final duty = alarm.shift.type.name;
    return '${alarm.day.day}일 $duty${KoreanParticle.topic(duty)} '
        '${FriendWords.names(names)}과 같아요';
  }
}
