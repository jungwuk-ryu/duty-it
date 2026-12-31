import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:flutter/widgets.dart';

/// A day's number at the top of its column, which names the day to screen
/// readers. Today is in the accent color; the selected day is filled, in the
/// accent color when it is today.
class DayHeader extends StatelessWidget {
  const DayHeader({
    super.key,
    required this.date,
    required this.metrics,
    required this.inMonth,
    required this.isSelected,
    required this.isToday,
    required this.count,
    required this.onTap,
    this.hasItem = false,
    this.notes = const [],
  });

  final DateTime date;
  final CalendarGridMetrics metrics;

  /// Whether it is a day of the month shown, rather than one around it.
  final bool inMonth;
  final bool isSelected;
  final bool isToday;

  /// How many entries the day has.
  final int count;
  final VoidCallback onTap;

  /// Whether something stands beside the number, which makes way for it.
  final bool hasItem;

  /// What else a screen reader is to tell of the day.
  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final (fill, ink) = switch ((isSelected, isToday)) {
      (true, true) => (colors.accent, AppColors.white),
      (true, false) => (colors.text, colors.canvas),
      (false, true) => (colors.accentSurface, colors.accent),
      _ when !inMonth => (AppColors.transparent, colors.disabled),
      _ => (
        AppColors.transparent,
        switch (date.weekday) {
          _ when KoreanHolidays.isHoliday(date) => duty.sunday,
          DateTime.sunday => duty.sunday,
          DateTime.saturday => duty.saturday,
          _ => colors.text,
        },
      ),
    };
    final emphasized = isSelected || isToday;
    // After the last day of the week there is only the edge of the page, and a
    // filled number is wider.
    final aside = !hasItem
        ? 0.0
        : date.weekday == DateTime.saturday
        ? 10.0
        : emphasized
        ? 6.0
        : 0.0;
    final number = Container(
      width: metrics.diameter,
      height: metrics.diameter,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
      child: Text(
        '${date.day}',
        style: TextStyle(
          color: ink,
          fontSize: 13,
          fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
          height: 1.30,
          letterSpacing: -.2,
        ),
      ),
    );
    return Semantics(
      label: [
        '${date.year}년 ${date.month}월 ${date.day}일',
        ?KoreanHolidays.nameOf(date),
        if (isToday) '오늘',
        if (count > 0) '일정 $count개',
        ...notes,
      ].join(', '),
      button: true,
      selected: isSelected,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Padding(
          padding: EdgeInsets.only(top: 2, bottom: 1, right: aside),
          child: Center(child: number),
        ),
      ),
    );
  }
}
