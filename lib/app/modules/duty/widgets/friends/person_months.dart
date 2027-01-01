import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_weekdays.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/time_together_card.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// This month and the next of somebody else, the way the calendar draws one's
/// own, and when they and I are both free.
class PersonMonths extends StatefulWidget {
  const PersonMonths({
    super.key,
    required this.id,
    required this.name,
    required this.together,
    required this.emptyOf,
    this.actionOn,
  });

  /// Their number in [together].
  final int id;
  final String name;
  final Together together;

  /// Stands in for a month nothing is known of.
  final Widget Function(DateTime month) emptyOf;

  /// What can be done with a day we both have time on.
  final (String, VoidCallback) Function(DateTime day)? actionOn;

  @override
  State<PersonMonths> createState() => _PersonMonthsState();
}

class _PersonMonthsState extends State<PersonMonths> {
  final _store = Get.find<DutyStore>();

  /// The next month rather than this one.
  bool _isNext = false;
  DateTime? _day;

  static DutyRoster _rosterOf(SharedRoster shown) => DutyRoster(
    types: {for (final day in shown.days.values) day.type.id: day.type},
    days: {
      for (final MapEntry(key: day, value: shared) in shown.days.entries)
        day: DutyDay(typeId: shared.type.id),
    },
  );

  @override
  Widget build(BuildContext context) {
    final today = widget.together.today;
    final months = [
      DateTime.utc(today.year, today.month),
      DateTime.utc(today.year, today.month + 1),
    ];
    final month = months[_isNext ? 1 : 0];
    final hasMonth = widget.together
        .rosterOf(widget.id)
        .days
        .keys
        .any((day) => DateUtils.isSameMonth(day, month));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Semantics(
              header: true,
              child: Text(
                '${month.month}월 근무',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.4,
                ),
              ),
            ),
            IntrinsicWidth(
              child: AppSegmentedControl<bool>(
                isCompact: true,
                segments: [
                  AppSegment(value: false, label: '${months.first.month}월'),
                  AppSegment(value: true, label: '${months.last.month}월'),
                ],
                selected: _isNext,
                onSelected: (isNext) => setState(() {
                  _isNext = isNext;
                  _day = null;
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (hasMonth) ..._month(month) else widget.emptyOf(month),
      ],
    );
  }

  List<Widget> _month(DateTime month) {
    final together = widget.together;
    final whole = <DateTime>[];
    final part = <DateTime>[];
    for (final day in DutyRoster.daysOf(month)) {
      if (day.isBefore(together.today)) continue;
      switch (together.on(day, [widget.id]).time) {
        case final time?:
          (time.isWholeDay ? whole : part).add(day);
        case null:
          break;
      }
    }
    TimeTogetherCard found(List<DateTime> days, String what, String note) {
      final action = widget.actionOn?.call(days.first);
      return TimeTogetherCard(
        eyebrow: '$what ${days.length}일',
        title: DutyWords.dayList(days),
        note: note,
        action: action?.$1,
        onAction: action?.$2,
      );
    }

    return [
      const DutyWeekdays(),
      DutyMonthGrid(
        month: month,
        metrics: DutyGridMetrics.dutiesOnly(context, month),
        roster: _rosterOf(together.rosterOf(widget.id)),
        today: together.today,
        chips: const [],
        entriesOn: (_) => const [],
        sharedOff: whole.toSet(),
        selectedDay: _day,
        onDay: (day) {
          if (!DateUtils.isSameMonth(day, month)) return;
          HapticFeedback.selectionClick();
          setState(() => _day = day == _day ? null : day);
        },
      ),
      const SizedBox(height: 12),
      if (_day case final day?)
        _dayCard(day)
      else if (whole.isNotEmpty)
        found(whole, '같이 쉬는 날', '날짜를 누르면 그날을 자세히 보여드려요')
      else if (part.isNotEmpty)
        found(part, '몇 시간 볼 수 있는 날', '종일 같이 쉬는 날은 없어요')
      else
        TimeTogetherCard(
          title: _store.roster.value.hasMonth(month)
              ? '남은 날 중에는 같이 비는 때가 없어요'
              : '내 ${month.month}월 근무표를 넣으면 같이 쉬는 날을 찾아드려요',
          isFound: false,
        ),
    ];
  }

  /// What the two of us do on [day].
  Widget _dayCard(DateTime day) {
    final together = widget.together;
    String of(SharedRoster roster) => switch (roster.typeOn(day)) {
      final type? => [
        type.name,
        if (!type.isOff) ?DutyWords.hours(type),
      ].join(' '),
      null => '아직 몰라요',
    };
    final isOver = day.isBefore(together.today);
    final freedom = together.on(day, [widget.id]);
    final time = isOver ? null : freedom.time;
    final action = time == null ? null : widget.actionOn?.call(day);
    return TimeTogetherCard(
      eyebrow: DutyWords.dateWithWeekday(day),
      title: switch (time) {
        final time? when time.isWholeDay => '종일 같이 쉬어요',
        final time? => '${FriendWords.free(time)} 같이 비어요',
        null when isOver => '지난 날이에요',
        null when freedom.isKnown => '같이 비는 때가 없어요',
        null => '같이 비는지 아직 몰라요',
      },
      note:
          '${widget.name} ${of(together.rosterOf(widget.id))} · '
          '나 ${of(SharedRoster.of(_store.roster.value, from: day, to: day))}',
      isFound: time != null,
      action: action?.$1,
      onAction: action?.$2,
    );
  }
}
