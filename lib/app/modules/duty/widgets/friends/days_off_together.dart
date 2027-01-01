import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/day_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/see_together.dart';
import 'package:duty_it/app/modules/duty/widgets/import/bring_in_duties.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The next days friends and I have all of off, under the calendar.
class DaysOffTogether extends StatelessWidget {
  const DaysOffTogether({
    super.key,
    required this.now,
    required this.roster,
    this.asksForMine = true,
  });

  /// Korea's wall clock.
  final DateTime now;
  final DutyRoster roster;

  /// Whether to ask for my own duties where there are none to come.
  final bool asksForMine;

  /// So many of the days get a row. The page about friends has them all.
  static const _most = 2;

  @override
  Widget build(BuildContext context) => switch (FriendService.current) {
    final service? => Obx(() => _build(context, service)),
    null => const SizedBox.shrink(),
  };

  Widget _build(BuildContext context, FriendService service) {
    if (!service.isOffered.value) return const SizedBox.shrink();
    final book = service.book.value;
    if (!service.isSignedIn.value || book.friends.isEmpty) {
      // Whether there are any is not known yet, or they are about to be asked
      // for on a card of their own.
      final isEarly = service.isSignedIn.value && book.at == null;
      if (isEarly || !Get.find<DutyStore>().setup.value.isOver) {
        return const SizedBox.shrink();
      }
      return _section([
        RecordLink(
          icon: Icons.person_add_alt_rounded,
          title: '친구 추가',
          note: '같이 쉬는 날이 여기에 모여요',
          onTap: () => unawaited(AddFriendSheet.show(context)),
        ),
      ]);
    }

    final together = Together(now: now, roster: roster, rosters: book.rosters);
    if (!together.knowsMine) {
      if (!asksForMine) return const SizedBox.shrink();
      return _section([
        RecordLink(
          icon: Icons.calendar_month_rounded,
          title: '내 근무표 넣기',
          note: '친구와 같이 쉬는 날을 찾아드려요',
          onTap: () => unawaited(bringInDuties()),
        ),
      ]);
    }
    return _section(
      _days(context, together, service.withDays),
      onMore: () => unawaited(seeTogether(scope: FriendScope.everyone)),
    );
  }

  static Widget _section(List<Widget> children, {VoidCallback? onMore}) =>
      RecordSection(
        title: '함께 쉬는 날',
        aside: onMore == null ? null : '2주 겹쳐보기',
        onAside: onMore,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
        children: children,
      );

  List<Widget> _days(
    BuildContext context,
    Together together,
    List<Friend> friends,
  ) {
    final days = [
      for (final day in together.days) together.meetingOn(day, friends),
    ];
    final whole = days.where((day) => day.whole.isNotEmpty).toList();
    final part = days.where((day) => day.hasAnybody).length - whole.length;
    final shown = whole.take(_most).toList();
    final more = whole.length - shown.length;
    final isAnyKnown = friends.any(
      (friend) => together.days.any(
        (day) => together.rosterOf(friend.id).typeOn(day) != null,
      ),
    );
    final note = switch ((more, part)) {
      _ when !isAnyKnown => '아직 보이는 친구 근무가 없어요.',
      (_, 0) when shown.isEmpty => '2주 안에 종일 같이 쉬는 날이 아직 없어요.',
      _ when shown.isEmpty =>
        '2주 안에 종일 같이 쉬는 날이 아직 없어요. 몇 시간 볼 수 있는 날은 $part일 있어요.',
      (0, 0) => null,
      (0, _) => '이 밖에 몇 시간 볼 수 있는 날이 $part일 더 있어요.',
      (_, 0) => '이 밖에 종일 같이 쉬는 날이 $more일 더 있어요.',
      _ => '이 밖에 종일 $more일, 몇 시간 $part일 더 볼 수 있어요.',
    };
    return [
      for (final (index, meeting) in shown.indexed) ...[
        if (index > 0)
          Divider(height: 1, thickness: 1, color: context.colors.border),
        _Day(
          meeting,
          today: together.today,
          title: _titleOf(meeting),
          onTap: () => unawaited(DutyDaySheet.show(context, meeting.day)),
        ),
      ],
      if (note != null)
        Padding(
          padding: EdgeInsets.fromLTRB(4, shown.isEmpty ? 10 : 2, 4, 10),
          child: RecordNote(note, top: 0),
        ),
    ];
  }

  /// What is special about a day off: its name, or how far into a few of them
  /// it is.
  String _titleOf(MeetingDay meeting) {
    final MeetingDay(:day, :mine) = meeting;
    return KoreanHolidays.nameOf(day) ??
        switch ((day.month, day.day)) {
          (12, 24) => '크리스마스 이브',
          (12, 31) => '한 해의 마지막 날',
          _ => DutyWords.restRun(roster.offRun(day)) ?? mine!.name,
        };
  }
}

class _Day extends StatelessWidget {
  const _Day(
    this.meeting, {
    required this.today,
    required this.title,
    required this.onTap,
  });

  final MeetingDay meeting;
  final DateTime today;
  final String title;
  final VoidCallback onTap;

  /// So many friends are named on a day.
  static const _most = 3;

  @override
  Widget build(BuildContext context) {
    final MeetingDay(:day, :whole, :part) = meeting;
    final count = whole.length + part.length;
    // One more takes no more room than saying that there is one.
    final shown = count <= _most + 1 ? count : _most;
    final people = [
      for (final friend in whole) (friend.name, '종일', true),
      for (final (:friend, :time) in part)
        (friend.name, MeetChip.wordsOf(time, spoken: true), false),
    ].take(shown);
    final rest = whole.length - shown;
    return DayRow(
      day: day,
      today: today,
      title: title,
      spoken: [
        title,
        for (final (name, time, _) in people) '$name $time',
        if (rest > 0) '종일 쉬는 친구 $rest명 더',
      ],
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final (name, time, isWhole) in people)
              _Person(name, time: time, isWhole: isWhole),
            if (rest > 0) _More('종일 쉬는 친구 $rest명 더'),
          ],
        ),
      ),
    );
  }
}

/// A friend, and when they have time.
class _Person extends StatelessWidget {
  const _Person(this.name, {required this.time, required this.isWhole});

  final String name;
  final String time;
  final bool isWhole;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.fromLTRB(4, 3, 9, 3),
      decoration: BoxDecoration(
        color: isWhole ? duty.okSurface : colors.mutedSurface,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          FriendFace(name: name, size: 18),
          Flexible(
            child: Text(
              '$name · $time',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _styleOf(isWhole ? duty.ok : colors.text),
            ),
          ),
        ],
      ),
    );
  }
}

class _More extends StatelessWidget {
  const _More(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 26),
    padding: const EdgeInsets.fromLTRB(10, 3, 10, 3),
    decoration: BoxDecoration(
      border: Border.all(color: context.colors.border),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Text(text, style: _styleOf(context.colors.secondaryText)),
  );
}

TextStyle _styleOf(Color color) => TextStyle(
  color: color,
  fontSize: 12.5,
  fontWeight: FontWeight.w700,
  height: 1.5,
  fontFeatures: const [FontFeature.tabularFigures()],
);
