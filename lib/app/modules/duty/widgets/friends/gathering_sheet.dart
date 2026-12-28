import 'dart:async';

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/first_days.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Who of a gathering starts to work when, with the way to say it of myself.
class GatheringSheet extends StatelessWidget {
  const GatheringSheet(this.groupId, {super.key});

  static Future<void> show(BuildContext context, int groupId) =>
      ConditionSheet.show(context, (_) => GatheringSheet(groupId));

  final int groupId;

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final book = Get.find<FriendService>().book.value;
      final group = book.group(groupId);
      if (group == null) {
        return const ConditionSheet(
          title: '지금은 볼 수 없는 그룹이에요',
          note: '그룹이 바뀌었어요',
          children: [SizedBox(height: 12)],
        );
      }
      return ConditionSheet(
        title: group.name,
        note: '시작일은 이 그룹 사람들에게만 보여요',
        applyLabel: group.startOn == null ? '내 시작일 넣기' : '내 시작일 바꾸기',
        onApply: () => unawaited(pickFirstDay(context, group)),
        children: [
          FirstDays(
            group,
            friends: book.friends,
            today: AppUtils.calendarDay(now),
          ),
          const SizedBox(height: 8),
        ],
      );
    }),
  );
}
