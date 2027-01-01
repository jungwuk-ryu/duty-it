import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/free_time.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/wide_button.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What friends do on [day], and when they have time for me.
class FriendsOnDay extends StatelessWidget {
  const FriendsOnDay({
    super.key,
    required this.day,
    required this.now,
    required this.roster,
  });

  final DateTime day;
  final DateTime now;
  final DutyRoster roster;

  /// So many of them are shown, once there are more than one over.
  static const _most = 3;

  @override
  Widget build(BuildContext context) => switch (FriendService.current) {
    final service? => Obx(() => _build(context, service)),
    null => const SizedBox.shrink(),
  };

  Widget _build(BuildContext context, FriendService service) {
    if (!service.isOffered.value) return const SizedBox.shrink();
    final beside = friendBesideMe();
    final together = Together(
      now: now,
      roster: roster,
      rosters: service.book.value.rosters,
    );
    final isOver = day.isBefore(together.today);
    final people = <_FriendOnDay>[
      for (final friend in service.withDays)
        // Of a day gone by, only whoever stands beside me in the calendar.
        if (friend.id == beside?.id ||
            !isOver && together.rosterOf(friend.id).typeOn(day) != null)
          (
            friend: friend,
            type: together.rosterOf(friend.id).typeOn(day),
            time: isOver ? null : together.on(day, [friend.id]).time,
          ),
    ];
    if (people.isEmpty) return const SizedBox.shrink();
    // Whoever is laid over mine comes first, then those with the most time.
    final sorted = [
      ...people.where((person) => person.friend.id == beside?.id),
      for (final matches in <bool Function(FreeTime?)>[
        (time) => time != null && time.isWholeDay,
        (time) => time != null && !time.isWholeDay,
        (time) => time == null,
      ])
        for (final person in people)
          if (person.friend.id != beside?.id && matches(person.time)) person,
    ];
    final shown = sorted.length <= _most + 1 ? sorted : sorted.take(_most);
    final free = people.where((person) => person.time != null).length;
    final isFreeLeft =
        free > shown.where((person) => person.time != null).length;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '친구',
            style: TextStyle(
              color: context.colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
          for (final person in shown) _Row(person),
          if (isFreeLeft)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: WideButton(
                label: '이날 볼 수 있는 친구 $free명 모두 보기',
                onTap: () => unawaited(MeetupSheet.show(context, day)),
              ),
            ),
        ],
      ),
    );
  }
}

typedef _FriendOnDay = ({Friend friend, DutyType? type, FreeTime? time});

class _Row extends StatelessWidget {
  const _Row(this.person);

  final _FriendOnDay person;

  @override
  Widget build(BuildContext context) {
    final (:friend, :type, :time) = person;
    return FriendRow(
      face: FriendFace(name: friend.name, size: 36),
      name: friend.name,
      note: [
        if (type == null) '아직 몰라요' else type.name,
        if (type != null && !type.isOff) ?DutyWords.hours(type),
      ].join(' · '),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (type != null) DutyTile(type, size: 30),
          if (time != null)
            MeetChip(
              time,
              scale: MediaQuery.textScalerOf(context)
                  .scale(1)
                  .clamp(1, 1.5)
                  .toDouble(),
            ),
        ],
      ),
      spoken: switch (time) {
        null => null,
        final time when time.isWholeDay => '종일 같이 쉬어요',
        final time => '${MeetChip.wordsOf(time, spoken: true)} 같이 비어요',
      },
      hint: '친구 보기',
      onTap: () => unawaited(FriendSheet.show(context, friend.id)),
    );
  }
}
