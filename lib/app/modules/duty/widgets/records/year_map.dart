import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/duty/duty_year_summary.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/models/record_views.dart';
import 'package:flutter/material.dart';

/// A year at a glance: a row for each month and a stroke for each day, with
/// the weekends of every month below each other. What the year is looked at
/// for stands out, and each row ends in its number.
class YearMap extends StatelessWidget {
  const YearMap({
    super.key,
    required this.roster,
    required this.year,
    required this.focus,
    required this.today,
    required this.onMonth,
  });

  final DutyRoster roster;
  final DutyYearSummary year;
  final YearFocus focus;
  final DateTime today;
  final ValueChanged<DateTime> onMonth;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaler = MediaQuery.textScalerOf(context);
    final most = year.filled.isEmpty
        ? 1.0
        : math.max(1.0, year.filled.map(focus.of).reduce(math.max));
    final labelWidth = scaler.scale(32);
    // The same for every focus, so that the days never move.
    final valueWidth = scaler.scale(62);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!year.isEmpty)
          ExcludeSemantics(
            child: Text(
              focus.unit,
              textAlign: TextAlign.end,
              style: TextStyle(color: colors.muted, fontSize: 11, height: 1.6),
            ),
          ),
        for (final month in year.months)
          _MonthRow(
            roster: roster,
            month: month,
            focus: focus,
            today: today,
            share: focus.of(month) / most,
            labelWidth: labelWidth,
            valueWidth: valueWidth,
            onTap: () => onMonth(month.month),
          ),
      ],
    );
  }
}

extension on YearFocus {
  /// The number a month is known by.
  double of(DutyMonthSummary month) => switch (this) {
    YearFocus.everything => month.workDays.toDouble(),
    YearFocus.nights => month.countOfKind(DutyKind.night).toDouble(),
    YearFocus.rest => month.restDays.toDouble(),
    YearFocus.redDays => month.workedRedDays.toDouble(),
    YearFocus.overtime => month.overtimeMinutes / 60,
  };

  String text(DutyMonthSummary month) => switch (this) {
    YearFocus.everything => '${month.workDays} · ${month.restDays}',
    _ => DutyWords.average(of(month)),
  };

  String get unit => switch (this) {
    YearFocus.everything => '근무 · 쉼',
    YearFocus.nights => '나이트',
    YearFocus.rest => '쉰 날',
    YearFocus.redDays => '일한 날',
    YearFocus.overtime => '시간',
  };
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({
    required this.roster,
    required this.month,
    required this.focus,
    required this.today,
    required this.share,
    required this.labelWidth,
    required this.valueWidth,
    required this.onTap,
  });

  final DutyRoster roster;
  final DutyMonthSummary month;
  final YearFocus focus;
  final DateTime today;
  final double share;
  final double labelWidth;
  final double valueWidth;
  final VoidCallback onTap;

  String get _spoken {
    if (!month.isStarted) return '${month.month.month}월, 비어 있어요';
    final others =
        month.workDays -
        month.countOfKind(DutyKind.day) -
        month.countOfKind(DutyKind.evening) -
        month.countOfKind(DutyKind.night);
    return [
      '${month.month.month}월',
      '데이 ${month.countOfKind(DutyKind.day)}번',
      '이브닝 ${month.countOfKind(DutyKind.evening)}번',
      '나이트 ${month.countOfKind(DutyKind.night)}번',
      if (others > 0) '그 밖의 근무 $others번',
      '쉰 날 ${month.restDays}일',
      if (month.overtimeMinutes > 0)
        '초과 ${DutyWords.length(month.overtimeMinutes)}',
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isNow = DateUtils.isSameMonth(month.month, today);
    return Semantics(
      button: true,
      label: _spoken,
      hint: '이 달 기록 보기',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 27),
          child: Row(
            children: [
              SizedBox(
                width: labelWidth,
                child: Text(
                  '${month.month.month}월',
                  maxLines: 1,
                  style: TextStyle(
                    color: isNow ? colors.accent : colors.secondaryText,
                    fontSize: 12,
                    fontWeight: isNow ? FontWeight.w800 : FontWeight.w600,
                    height: 1.3,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Expanded(
                child: CustomPaint(
                  size: const Size.fromHeight(27),
                  painter: _DaysPainter(
                    roster: roster,
                    month: month.month,
                    focus: focus,
                    today: today,
                    duty: DutyColors.of(context),
                    quiet: colors.border,
                    band: colors.mutedSurface,
                    strong: colors.accent,
                  ),
                ),
              ),
              SizedBox(
                width: valueWidth,
                child: month.isStarted
                    ? _Value(
                        text: focus.text(month),
                        share: focus == YearFocus.everything ? null : share,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A month's number, behind a bar where the number is a single one.
class _Value extends StatelessWidget {
  const _Value({required this.text, required this.share});

  final String text;
  final double? share;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final number = Text(
      text,
      maxLines: 1,
      textAlign: TextAlign.end,
      style: TextStyle(
        color: colors.text,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        height: 1.3,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    if (share == null) return number;
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: share!.clamp(0, 1),
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: colors.icon,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(26),
            child: number,
          ),
        ],
      ),
    );
  }
}

/// How long overtime was, in the three steps the map tells apart.
int overtimeStep(int minutes) => switch (minutes) {
  <= 0 => 0,
  <= 30 => 1,
  <= 60 => 2,
  _ => 3,
};

const _overtimeStrength = [0.0, .38, .68, 1.0];

class _DaysPainter extends CustomPainter {
  const _DaysPainter({
    required this.roster,
    required this.month,
    required this.focus,
    required this.today,
    required this.duty,
    required this.quiet,
    required this.band,
    required this.strong,
  });

  final DutyRoster roster;
  final DateTime month;
  final YearFocus focus;
  final DateTime today;
  final DutyColors duty;

  /// Days that are not looked at.
  final Color quiet;

  /// Behind the weekends.
  final Color band;
  final Color strong;

  /// Weeks begin on Monday here, so that a weekend stays together. A month
  /// reaches into the 37th column at most.
  static const _columns = 37;

  Color? _colorOf(DateTime day, DutyType type) {
    final tone = duty.toneOf(type.kind);
    return switch (focus) {
      YearFocus.everything =>
        type.kind == DutyKind.off ? duty.recovery : tone.chart,
      YearFocus.nights => type.isNight ? tone.chart : quiet,
      YearFocus.rest => type.isOff ? tone.chart : quiet,
      YearFocus.redDays =>
        !KoreanHolidays.isRedDay(day)
            ? quiet
            : type.isOff
            ? duty.recovery
            : tone.chart,
      YearFocus.overtime => switch (overtimeStep(
        roster.dayOf(day).overtimeMinutes ?? 0,
      )) {
        0 => quiet,
        final step => Color.lerp(quiet, strong, _overtimeStrength[step]),
      },
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 1.5;
    final step = (size.width + gap) / _columns;
    final width = step - gap;
    final paint = Paint();
    for (var column = 5; column < _columns; column += 7) {
      final last = math.min(column + 1, _columns - 1);
      canvas.drawRect(
        Rect.fromLTRB(
          column * step - gap / 2,
          0,
          last * step + width + gap / 2,
          size.height,
        ),
        paint..color = band,
      );
    }
    final lead = month.weekday - 1;
    const height = 17.0;
    final top = (size.height - height) / 2 + 1;
    for (final (index, day) in DutyRoster.daysOf(month).indexed) {
      final left = (lead + index) * step;
      final shape = RRect.fromLTRBR(
        left,
        top,
        left + width,
        top + height,
        const Radius.circular(1.5),
      );
      if (day == today) {
        canvas.drawCircle(
          Offset(left + width / 2, top - 3),
          1.75,
          paint..color = strong,
        );
      }
      final type = roster.typeOn(day);
      if (type == null || type.kind == DutyKind.unknown) {
        canvas.drawRRect(
          shape.deflate(.4),
          Paint()
            ..color = duty.outline
            ..style = PaintingStyle.stroke
            ..strokeWidth = .8,
        );
        continue;
      }
      canvas.drawRRect(shape, paint..color = _colorOf(day, type)!);
    }
  }

  @override
  bool shouldRepaint(_DaysPainter oldDelegate) =>
      roster != oldDelegate.roster ||
      month != oldDelegate.month ||
      focus != oldDelegate.focus ||
      today != oldDelegate.today ||
      duty != oldDelegate.duty;
}

/// What the colors of the map stand for.
class YearMapLegend extends StatelessWidget {
  const YearMapLegend({super.key, required this.focus, required this.kinds});

  final YearFocus focus;

  /// Those the year has.
  final Set<DutyKind> kinds;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    Color overtime(int step) =>
        Color.lerp(colors.border, colors.accent, _overtimeStrength[step])!;
    final entries = <(Color, String)>[
      ...switch (focus) {
        YearFocus.everything || YearFocus.redDays => [
          (duty.day.chart, '데이'),
          (duty.evening.chart, '이브닝'),
          (duty.night.chart, '나이트'),
          (duty.recovery, '오프'),
          if (kinds.contains(DutyKind.leave)) (duty.leave.chart, '휴가'),
          if (kinds.contains(DutyKind.education) ||
              kinds.contains(DutyKind.call))
            (duty.education.chart, '교육·대기'),
        ],
        YearFocus.nights => [(duty.night.chart, '나이트')],
        YearFocus.rest => [(duty.off.chart, '오프'), (duty.leave.chart, '휴가')],
        YearFocus.overtime => [
          (overtime(1), '30분까지'),
          (overtime(2), '1시간까지'),
          (overtime(3), '더 길게'),
        ],
      },
      (colors.mutedSurface, '주말'),
    ];
    return ExcludeSemantics(
      child: Wrap(
        spacing: 11,
        runSpacing: 4,
        children: [
          for (final (color, label) in entries)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                Container(
                  width: 9,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    border: color == colors.mutedSurface
                        ? Border.all(color: colors.border)
                        : null,
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
