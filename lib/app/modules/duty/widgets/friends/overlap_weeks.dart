import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/free_time.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_roster_first.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/time_together_card.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/widgets/filter_switch.dart';
import 'package:flutter/material.dart';

/// The rosters of a few friends under mine for the coming two weeks, and when
/// all of us have time.
class OverlapWeeks extends StatelessWidget {
  const OverlapWeeks({
    super.key,
    required this.together,
    required this.friends,
    required this.leftOut,
    required this.onToggle,
    required this.meetups,
  });

  final Together together;
  final List<Friend> friends;

  /// Those of [friends] that are not laid over mine for now.
  final Set<int> leftOut;
  final ValueChanged<int> onToggle;
  final Meetups meetups;

  @override
  Widget build(BuildContext context) {
    final chosen = [
      for (final friend in friends)
        if (!leftOut.contains(friend.id)) friend,
    ];
    final ids = [for (final friend in chosen) friend.id];
    final common = {
      for (final day in together.days) day: together.on(day, ids),
    };
    return RecordSection(
      title: '2주 겹쳐보기',
      aside: '자는 시간과 출퇴근은 뺐어요',
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 14),
      children: [
        if (friends.length > 1) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: _sides,
            child: Row(
              spacing: 6,
              children: [
                for (final friend in friends)
                  FilterSwitch(
                    label: friend.name,
                    spoken: '${friend.name} 겹쳐보기',
                    isOn: !leftOut.contains(friend.id),
                    leading: Opacity(
                      opacity: leftOut.contains(friend.id) ? .4 : 1,
                      child: FriendFace(
                        name: friend.name,
                        id: friend.id,
                        size: 20,
                      ),
                    ),
                    onTap: () => onToggle(friend.id),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
        ],
        Padding(
          padding: _sides,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _overlaid(chosen, common),
          ),
        ),
      ],
    );
  }

  static const _sides = EdgeInsets.symmetric(horizontal: 14);

  List<Widget> _overlaid(
    List<Friend> chosen,
    Map<DateTime, Freedom> common,
  ) => [
    LayoutBuilder(
      builder: (context, room) {
        // Beside each other where there is room for all of them.
        final across = room.maxWidth < 540 ? 7 : Together.daysAhead;
        return Column(
          spacing: 14,
          children: [
            for (var i = 0; i < together.days.length; i += across)
              _Weeks(
                days: together.days.sublist(i, i + across),
                together: together,
                friends: chosen,
                common: common,
              ),
          ],
        );
      },
    ),
    if (chosen.isEmpty)
      const RecordNote('친구를 고르면 다 같이 비는 때를 찾아드려요')
    else if (!together.knowsMine)
      const MyRosterFirst()
    else ...[
      RecordNote(
        '종일은 다 같이 하루 쉬는 날, 시각은 같이 비기 시작하는 때예요.'
        '${common.values.every((freedom) => freedom.isKnown) ? '' : ' ?는 근무를 아직 모르는 날이에요.'}',
      ),
      const SizedBox(height: 12),
      _Soonest(together: together, friends: chosen, meetups: meetups),
    ],
  ];
}

/// Some days of everybody, one under the other. The days all have off stand
/// out as columns.
class _Weeks extends StatelessWidget {
  const _Weeks({
    required this.days,
    required this.together,
    required this.friends,
    required this.common,
  });

  final List<DateTime> days;
  final Together together;
  final List<Friend> friends;
  final Map<DateTime, Freedom> common;

  bool _isWhole(DateTime day) => common[day]!.time?.isWholeDay ?? false;

  @override
  Widget build(BuildContext context) {
    final nameWidth = DutyStrip.nameWidthOf(context);
    final hasFriends = friends.isNotEmpty;
    DutyStrip row(String name, DutyType? Function(DateTime) typeOn) =>
        DutyStrip(
          days: days,
          nameWidth: nameWidth,
          name: ExcludeSemantics(child: StripName(name)),
          cell: (day) => ExcludeSemantics(
            child: StripColumn(
              isMarked: _isWhole(day),
              isLast: !hasFriends,
              child: StripDuty(typeOn(day)),
            ),
          ),
        );
    return Column(
      children: [
        DutyStrip(
          days: days,
          nameWidth: nameWidth,
          cell: (day) => StripColumn(
            isMarked: _isWhole(day),
            isFirst: true,
            child: _DateButton(day, this),
          ),
        ),
        row('나', together.mine.typeOn),
        for (final friend in friends)
          row(friend.name, together.rosterOf(friend.id).typeOn),
        if (hasFriends)
          DutyStrip(
            days: days,
            nameWidth: nameWidth,
            name: const ExcludeSemantics(
              child: StripName('다 같이', isStrong: true),
            ),
            cell: (day) => ExcludeSemantics(
              child: StripColumn(
                isMarked: _isWhole(day),
                isLast: true,
                child: _Common(common[day]!),
              ),
            ),
          ),
      ],
    );
  }

  /// All that stands under [day], for somebody who hears it.
  String _spoken(DateTime day) {
    String of(DutyType? type) => type?.name ?? '모름';
    final freedom = common[day]!;
    return [
      DutyWords.dateWithWeekday(day),
      if (AppUtils.isSameDay(day, together.today)) '오늘',
      '나 ${of(together.mine.typeOn(day))}',
      for (final friend in friends)
        '${friend.name} ${of(together.rosterOf(friend.id).typeOn(day))}',
      if (friends.isNotEmpty)
        switch (freedom.time) {
          final time? => '다 같이 ${FriendWords.free(time)}',
          _ when freedom.isKnown => '다 같이 비는 때 없음',
          _ => '다 같이 비는지 아직 몰라요',
        },
    ].join(', ');
  }
}

class _DateButton extends StatelessWidget {
  const _DateButton(this.day, this.weeks);

  final DateTime day;
  final _Weeks weeks;

  @override
  Widget build(BuildContext context) {
    void open() => unawaited(DutyDaySheet.show(context, day));
    return Semantics(
      button: true,
      label: weeks._spoken(day),
      hint: '이날 열기',
      excludeSemantics: true,
      onTap: open,
      child: InkResponse(
        onTap: open,
        radius: 26,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: StripDate(day, today: weeks.together.today),
        ),
      ),
    );
  }
}

class _Common extends StatelessWidget {
  const _Common(this.freedom);

  final Freedom freedom;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final time = freedom.time;
    final isWhole = time?.isWholeDay ?? false;
    final text = switch (time) {
      null => freedom.isKnown ? '–' : '?',
      _ when isWhole => '종일',
      final time => '${DutyWords.clock(time.from)}~',
    };
    return Container(
      height: 30,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          padding: isWhole
              ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
              : null,
          decoration: isWhole
              ? BoxDecoration(
                  color: duty.ok,
                  borderRadius: BorderRadius.circular(8),
                )
              : null,
          child: Text(
            text,
            textScaler: MediaQuery.textScalerOf(context)
                .clamp(maxScaleFactor: 1.3),
            style: TextStyle(
              color: isWhole
                  ? context.colors.surface
                  : time == null
                  ? context.colors.muted
                  : duty.ok,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: -.3,
              fontFeatures: const [FontFeature.tabularFigures()],
              height: 1.4,
            ),
          ),
        ),
      ),
    );
  }
}

/// The first time all of us have, and putting it down.
class _Soonest extends StatelessWidget {
  const _Soonest({
    required this.together,
    required this.friends,
    required this.meetups,
  });

  final Together together;
  final List<Friend> friends;
  final Meetups meetups;

  @override
  Widget build(BuildContext context) {
    final ids = [for (final friend in friends) friend.id];
    final first = together.firstWith(ids);
    if (first == null) {
      final unsure = together.days.where(
        (day) => !together.on(day, ids).isKnown,
      );
      return TimeTogetherCard(
        title: unsure.isEmpty
            ? '2주 안에는 다 같이 비는 때가 없어요'
            : '다 같이 비는 때를 아직 못 찾았어요',
        note: unsure.isEmpty
            ? friends.length > 1
                  ? '친구를 줄이면 더 찾을 수 있어요'
                  : null
            : '근무를 모르는 날이 ${unsure.length}일 있어요',
        isFound: false,
      );
    }
    final (:day, :time) = first;
    return TimeTogetherCard(
      eyebrow: '가장 빨리 다 같이',
      title: '${DutyWords.dateWithWeekday(day)} ${FriendWords.free(time)}',
      note:
          '${FriendWords.howLong(time)} 같이 ${time.isWholeDay ? '쉬어요' : '비어요'}',
      action: meetups.on(day) == null ? '약속 잡기' : '약속 보기',
      onAction: () =>
          unawaited(MeetupSheet.show(context, day, chosen: friends)),
    );
  }
}
