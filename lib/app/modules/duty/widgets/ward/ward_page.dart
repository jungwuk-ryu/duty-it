import 'dart:async';

import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/comes_into_sight.dart';
import 'package:duty_it/app/modules/duty/widgets/card_columns.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_board.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_differences.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_head.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_month_section.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_upload.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// A ward I am in: its people, who of them works when, and its rosters.
class WardPage extends StatelessWidget {
  const WardPage({
    super.key,
    required this.ward,
    required this.now,
    required this.look,
  });

  final Ward ward;
  final DateTime now;
  final FriendsLook look;

  @override
  Widget build(BuildContext context) => Obx(() {
    final service = Get.find<FriendService>();
    final keeper = service.ward;
    final differences = keeper.openDifferences;
    // Whoever looks after a second ward, or is still in the one they left, is
    // not in its roster by mistake.
    final isMissing =
        ward.months.isNotEmpty &&
        service.wards.all.every((it) => !(it.ward?.me.isInRoster ?? false));
    // What others wrote in their own calendars shows without a roster.
    final isEmpty =
        ward.months.isEmpty &&
        keeper.rosters.value.values.every(
          (roster) => roster.people.every(
            (person) => person.memberId == ward.me.id || person.roster.isEmpty,
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WardHead(ward),
        if (isMissing)
          DutyCard(
            title: '근무표에서 내 이름을 못 찾았어요',
            note: '지금 이름은 ‘${ward.me.name}’. 근무표와 같아야 채워져요.',
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: DutyCardButton(
                icon: Icons.badge_outlined,
                label: '이름 고치기',
                onTap: () => unawaited(WardNameSheet.show(context)),
              ),
            ),
          ),
        if (differences.isNotEmpty) WardDifferencesCard(differences),
        if (isEmpty)
          _FirstRoster(ward, month: AppUtils.calendarDay(now))
        else
          // A whole month of everybody in one sight comes first.
          ...AdaptiveLayout.isWideWindow(context)
              ? [_month(keeper), _day()]
              : CardColumns.besideFold(context) == null
              ? [_day(), _month(keeper)]
              : [
                  CardColumns(children: [_day(), _month(keeper)]),
                ],
      ],
    );
  });

  Widget _day() => WardBoard(
    key: const ValueKey('day'),
    ward: ward,
    now: now,
    picked: look.wardDay.value,
    onPick: (day) => look.wardDay.value = day,
  );

  Widget _month(WardKeeper keeper) => ComesIntoSight(
    key: const ValueKey('month'),
    isDue:
        look.isWardMonthDue &&
        keeper.rosters.value.containsKey(look.wardMonth.value),
    onDone: () => look.isWardMonthDue = false,
    child: WardMonthSection(
      ward: ward,
      now: now,
      picked: look.wardMonth.value,
      onPick: (month) => look
        ..isWardMonthDue = false
        ..wardMonth.value = month,
      isWhole: look.showsWholeWard.value,
      onWhole: () => look.showsWholeWard.value = true,
    ),
  );
}

/// There is no roster yet, nor anything else to be seen of the others.
class _FirstRoster extends StatelessWidget {
  const _FirstRoster(this.ward, {required this.month});

  final Ward ward;
  final DateTime month;

  @override
  Widget build(BuildContext context) => DutyCard(
    title: '아직 보이는 근무 없음',
    note: ward.me.canUpload
        ? '근무표를 올리면 한 번에 채워져요.'
        : WardWords.whoUploads(ward),
    child: ward.me.canUpload
        ? Align(
            alignment: AlignmentDirectional.centerStart,
            child: DutyCardButton(
              icon: Icons.photo_camera_outlined,
              label: '근무표 올리기',
              onTap: () => unawaited(uploadWardRoster(month)),
            ),
          )
        : const SizedBox.shrink(),
  );
}
