import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/friends/ward_day.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_member_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_month_gate.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_months.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_pill.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:flutter/material.dart';

/// Who of the ward works when on a day, and with whom I do.
class WardBoard extends StatelessWidget {
  const WardBoard({
    super.key,
    required this.ward,
    required this.now,
    required this.picked,
    required this.onPick,
  });

  final Ward ward;
  final DateTime now;

  /// The day looked at, null for the one that is on.
  final DateTime? picked;
  final ValueChanged<DateTime?> onPick;

  @override
  Widget build(BuildContext context) {
    final today = AppUtils.calendarDay(now);
    final on = WardDay.at(now);
    final day = picked ?? on;
    final (first, last) = WardMonths.of(ward, today);
    final end = DateTime.utc(last.year, last.month + 1, 0);
    void go(int days) {
      final other = DutyRoster.dayAfter(day, days);
      onPick(other == on ? null : other);
    }

    return RecordSection(
      title: switch (day.difference(today).inDays) {
        // Those of the night before are still at it.
        -1 when day == on => '지금 누가 일해요',
        < 0 => '누가 일했어요',
        0 => '오늘 누가 일해요',
        1 => '내일 누가 일해요',
        _ => '누가 일해요',
      },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StepButton(
            icon: Icons.chevron_left_rounded,
            label: '전날 보기',
            onTap: day.isAfter(first) ? () => go(-1) : null,
          ),
          Flexible(
            child: Semantics(
              liveRegion: true,
              child: Text(
                '${DutyWords.shortDate(day)} ${DutyWords.weekday(day)}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  height: 1.4,
                ),
              ),
            ),
          ),
          StepButton(
            icon: Icons.chevron_right_rounded,
            label: '다음 날 보기',
            onTap: day.isBefore(end) ? () => go(1) : null,
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      children: [
        WardMonthGate(
          month: DateTime.utc(day.year, day.month),
          builder: (context, roster) => _Day(
            WardDay.of(day, roster.people, me: ward.me.id),
            now: now,
            isWhole: roster.isUploaded,
            me: ward.me.id,
          ),
        ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(
    this.day, {
    required this.now,
    required this.isWhole,
    required this.me,
  });

  final WardDay day;
  final DateTime now;
  final bool isWhole;
  final int me;

  static final _off = DutyType.builtInById['O']!;

  @override
  Widget build(BuildContext context) {
    if (day.isEmpty) return const RecordNote('이날 근무표는 아직 없어요.', top: 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RecordHeadline(WardWords.myDay(day, isWhole: isWhole, now: now)),
        const SizedBox(height: 14),
        for (final (index, (type, name, people, isOn)) in [
          for (final shift in day.shifts)
            (
              shift.type,
              shift.type.name,
              shift.people,
              shift.isOnAt(now, day: day.day),
            ),
          if (day.off.isNotEmpty)
            (_off, day.isPastAt(now) ? '쉬었어요' : '쉬어요', day.off, false),
        ].indexed) ...[
          if (index > 0) const RecordDivider(space: 12),
          _Shift(
            type: type,
            name: name,
            hours: WardWords.hours(type),
            isOn: isOn,
            people: people,
            me: me,
          ),
        ],
        if (day.unknown.isNotEmpty)
          RecordNote('${day.unknown.length}명은 이날 근무가 아직 없어요.', top: 14),
      ],
    );
  }
}

/// A shift with everybody who has it.
class _Shift extends StatelessWidget {
  const _Shift({
    required this.type,
    required this.name,
    required this.hours,
    required this.isOn,
    required this.people,
    required this.me,
  });

  final DutyType type;
  final String name;
  final String? hours;
  final bool isOn;
  final List<WardPerson> people;
  final int me;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final about = [?hours, '${people.length}명'].join(' · ');
    final head = Semantics(
      container: true,
      label: [name, about, if (isOn) '지금 근무 중'].join(', '),
      excludeSemantics: true,
      child: Row(
        children: [
          DutyTile(type, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.3,
                        height: 1.35,
                      ),
                    ),
                    if (isOn) const _Now(),
                  ],
                ),
                Text(
                  about,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 12.5,
                    letterSpacing: -.2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final names = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final person in people)
          WardPill.of(
            person,
            me: me,
            onTap: !person.hasJoined || person.memberId == me
                ? null
                : () => unawaited(
                    WardMemberSheet.show(context, person.memberId!),
                  ),
          ),
      ],
    );
    if (stacksForText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [head, names],
      );
    }
    return Row(
      spacing: 10,
      children: [
        SizedBox(width: 134, child: head),
        Expanded(child: names),
      ],
    );
  }
}

class _Now extends StatelessWidget {
  const _Now();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: context.colors.accentSurface,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      '지금',
      style: TextStyle(
        color: context.colors.accent,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        height: 1.4,
      ),
    ),
  );
}
