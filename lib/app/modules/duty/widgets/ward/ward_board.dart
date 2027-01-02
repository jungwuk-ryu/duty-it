import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/friends/ward_day.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/even_rows.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_head.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_member_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_month_gate.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_months.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_pill.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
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
        -1 when day == on => '지금 일하는 사람',
        < 0 => '일한 사람',
        0 => '오늘 일하는 사람',
        1 => '내일 일하는 사람',
        _ => '일하는 사람',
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

  /// So wide a shift is good to read beside another.
  static const _width = 200.0;

  @override
  Widget build(BuildContext context) {
    if (day.isEmpty) return const RecordNote('이날 근무표 없음', top: 0);
    final shifts = [
      for (final shift in day.shifts)
        (
          shift.type,
          shift.type.name,
          shift.people,
          shift.isOnAt(now, day: day.day),
        ),
      if (day.off.isNotEmpty) (_off, '쉬는 사람', day.off, false),
      if (day.elsewhere.isNotEmpty) (null, '다른 병동', day.elsewhere, false),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RecordHeadline(WardWords.myDay(day, isWhole: isWhole, now: now)),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, room) {
            final isBeside =
                room.maxWidth >= _width * 3 && !stacksForText(context);
            final parts = [
              for (final (type, name, people, isOn) in shifts)
                _Shift(
                  type: type,
                  name: name,
                  hours: type == null ? null : WardWords.hours(type),
                  isOn: isOn,
                  people: people,
                  me: me,
                  isStacked: isBeside || stacksForText(context),
                ),
            ];
            return isBeside
                ? _beside(
                    context,
                    parts,
                    perRow(
                      parts.length,
                      most: math.min(4, room.maxWidth ~/ _width),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (index, part) in parts.indexed) ...[
                        if (index > 0) const RecordDivider(space: 12),
                        part,
                      ],
                    ],
                  );
          },
        ),
        if (day.unknown.isNotEmpty)
          RecordNote('${day.unknown.length}명은 이날 근무 없음', top: 14),
      ],
    );
  }

  /// The shifts as the columns of a board, [across] of them in a row.
  Widget _beside(BuildContext context, List<Widget> parts, int across) =>
      Column(
        spacing: _gap,
        children: [
          for (var i = 0; i < parts.length; i += across)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _gap,
                children: [
                  for (var j = i; j < i + across; j++)
                    Expanded(
                      child: j < parts.length
                          ? Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: context.colors.border,
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: parts[j],
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      );

  static const _gap = 8.0;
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
    required this.isStacked,
  });

  /// Null for those who are at work, but not here.
  final DutyType? type;
  final String name;
  final String? hours;
  final bool isOn;
  final List<WardPerson> people;
  final int me;

  /// The people stand under the shift rather than beside it.
  final bool isStacked;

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
          if (type case final type?)
            DutyTile(type, size: 38)
          else
            const SizedBox(
              width: 38,
              child: Center(child: IconTile(WardHead.icon)),
            ),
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
    if (isStacked) {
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
