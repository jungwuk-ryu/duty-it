import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:flutter/widgets.dart';

/// A day's number at the top of its column, which names the day to screen
/// readers. Today is in the accent color; the selected day is filled, in the
/// accent color when it is today. In a compact month, dots under the number
/// tell which kinds of dates the day has.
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
    this.tones,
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

  /// The kinds of dates on the day, for a compact month; null for a month
  /// that marks them in full.
  final List<CalendarTone>? tones;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (fill, ink) = switch ((isSelected, isToday)) {
      (true, true) => (colors.accent, AppColors.white),
      (true, false) => (colors.text, colors.canvas),
      (false, true) => (colors.accentSurface, colors.accent),
      _ when !inMonth => (AppColors.transparent, colors.disabled),
      _ => (
        AppColors.transparent,
        switch (date.weekday) {
          DateTime.sunday => colors.accent,
          DateTime.saturday => colors.link,
          _ => colors.text,
        },
      ),
    };
    final emphasized = isSelected || isToday;
    final number = Container(
      width: metrics.diameter,
      height: metrics.diameter,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
      child: Text(
        '${date.day}',
        style: TextStyle(
          color: ink,
          fontSize: 12,
          fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
          height: 1.30,
          letterSpacing: -.2,
        ),
      ),
    );
    final tones = this.tones;
    return Semantics(
      label: [
        '${date.year}년 ${date.month}월 ${date.day}일',
        if (isToday) '오늘',
        if (count > 0) '일정 $count개',
      ].join(', '),
      button: true,
      selected: isSelected,
      onTap: onTap,
      child: ExcludeSemantics(
        child: tones == null
            ? Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 1),
                child: Center(child: number),
              )
            : SizedBox(
                height: metrics.compactWeek,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    number,
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 4,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          for (final tone in tones.take(3))
                            SizedBox.square(
                              dimension: 4,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.toneInk(tone),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
