import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_weekdays.dart';
import 'package:flutter/material.dart';

/// The days of [month] to tap in a sheet, under the names of the weekdays.
class MonthDays extends StatelessWidget {
  const MonthDays({super.key, required this.month, required this.dayBuilder});

  final DateTime month;
  final Widget Function(DateTime day) dayBuilder;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const DutyWeekdays(),
      for (final week in dutyWeeksOf(month))
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: switch (DutyRoster.dayAfter(week, i)) {
                  final day when day.month == month.month => dayBuilder(day),
                  _ => const SizedBox.shrink(),
                },
              ),
          ],
        ),
    ],
  );
}

/// One day of [MonthDays]: a number in a circle that is filled once chosen,
/// with something small under it.
class MonthDay extends StatelessWidget {
  const MonthDay({
    super.key,
    required this.day,
    required this.isChosen,
    required this.onTap,
    this.isToday = false,
    this.fill,
    this.ink,
    this.rim,
    this.mark,
    this.note,
  });

  final DateTime day;
  final bool isChosen;

  /// Null for a day that is out of reach.
  final VoidCallback? onTap;
  final bool isToday;

  /// How a chosen day looks: what fills it, its number and its rim. Without
  /// them it is tinted in the app's color.
  final Color? fill;
  final Color? ink;
  final Color? rim;

  /// Under the number.
  final Widget? mark;

  /// What else a screen reader says of it.
  final String? note;

  static const _size = 44.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final holiday = KoreanHolidays.nameOf(day);
    final own = day.weekday == DateTime.sunday || holiday != null
        ? duty.sunday
        : day.weekday == DateTime.saturday
        ? duty.saturday
        : colors.text;
    final onTap = this.onTap;
    return Semantics(
      button: true,
      toggled: isChosen,
      enabled: onTap != null,
      label: [
        DutyWords.dateWithWeekday(day),
        ?holiday,
        if (isToday) '오늘',
        ?note,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Center(
            child: Opacity(
              opacity: onTap == null ? .32 : 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: _size,
                height: _size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isChosen
                      ? fill ?? colors.accentSurface
                      : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isChosen
                        ? rim ?? colors.accent
                        : isToday
                        ? colors.border
                        : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${day.day}',
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.4),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: TextStyle(
                        color: isChosen ? ink ?? own : own,
                        fontSize: 16,
                        fontWeight: isChosen
                            ? FontWeight.w800
                            : FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                    ?mark,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
