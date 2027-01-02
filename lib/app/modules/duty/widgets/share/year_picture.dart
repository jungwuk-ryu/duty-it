import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/duty/duty_year_summary.dart';
import 'package:duty_it/app/core/duty/duty_year_words.dart';
import 'package:duty_it/app/modules/duty/models/record_views.dart';
import 'package:duty_it/app/modules/duty/widgets/records/year_map.dart';
import 'package:duty_it/app/modules/duty/widgets/share/picture_head.dart';
import 'package:duty_it/app/modules/duty/widgets/share/picture_sheet.dart';
import 'package:flutter/material.dart';

/// A year of the roster as a picture for others: what it came to, how its days
/// went, and when it was longest and most.
class YearPicture extends StatelessWidget {
  const YearPicture({
    super.key,
    required this.roster,
    required this.year,
    required this.today,
    this.name,
    this.hasOvertime = false,
  });

  final DutyRoster roster;
  final DutyYearSummary year;
  final DateTime today;

  /// Whose it is, where that is known.
  final String? name;

  /// Whether it tells of overtime.
  final bool hasOvertime;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    int sum(int Function(DutyMonthSummary month) value) => year.sum(value);
    final facts = [
      ('한 주 평균', '${DutyYearWords.hoursPerWeek(year)}시간'),
      (
        '주말·공휴일 근무',
        '${sum((month) => month.knownRedDays)}일 중 '
            '${sum((month) => month.workedRedDays)}일',
      ),
      for (final (what, value) in DutyYearWords.highlights(year))
        (what.label, value),
      if (hasOvertime)
        ('초과 근무', DutyWords.length(sum((month) => month.overtimeMinutes))),
    ];
    return PictureSheet(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PictureHead(
              name == null ? '${year.year}년 근무' : '$name의 ${year.year}년',
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                for (final (label, value, unit) in [
                  ('일한 날', sum((month) => month.workDays), '일'),
                  ('쉰 날', sum((month) => month.restDays), '일'),
                  ('나이트', sum(DutyYearWords.nights), '번'),
                ])
                  Expanded(child: _number(context, label, '$value', unit)),
              ],
            ),
            const SizedBox(height: 10),
            YearMap(
              roster: roster,
              year: year,
              focus: YearFocus.everything,
              // Whoever gets it looks at it on another day.
              today: DateTime.utc(0),
              onMonth: (_) {},
            ),
            const SizedBox(height: 10),
            YearMapLegend(
              focus: YearFocus.everything,
              kinds: {
                for (final day in roster.days.keys)
                  if (day.year == year.year) ?roster.typeOn(day)?.kind,
              },
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: colors.border),
            const SizedBox(height: 6),
            for (final (label, value) in facts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  spacing: 12,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.2,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (roster.hasPlans(year.year, after: today))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${today.year}년 ${DutyWords.date(today)} 기준, '
                  '그 뒤는 예정된 근무',
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _number(
    BuildContext context,
    String label,
    String value,
    String unit,
  ) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: colors.secondaryText,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
        Text.rich(
          TextSpan(
            text: value,
            children: [
              TextSpan(
                text: unit,
                style: const TextStyle(fontSize: 15, letterSpacing: -.2),
              ),
            ],
          ),
          style: TextStyle(
            color: colors.text,
            fontSize: 32,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
            height: 1.25,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
