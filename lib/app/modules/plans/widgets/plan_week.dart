import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_weekdays.dart';
import 'package:flutter/material.dart';

/// The week an appointment falls into, as one's own calendar has it: with the
/// duties, what else is on, and the appointment in its place before it is put
/// there. A tap on a day moves it there.
class PlanWeek extends StatelessWidget {
  const PlanWeek({
    super.key,
    required this.plan,
    required this.today,
    required this.roster,
    required this.entries,
    required this.onDay,
  });

  final Plan plan;
  final DateTime today;

  /// Null for somebody who has no duties.
  final DutyRoster? roster;

  /// What the calendar has for the days around.
  final List<CalendarEntry> entries;
  final ValueChanged<DateTime> onDay;

  /// The Sunday before [day], or itself.
  static DateTime weekOf(DateTime day) =>
      DutyRoster.dayAfter(day, -(day.weekday % 7));

  @override
  Widget build(BuildContext context) {
    final week = weekOf(plan.day);
    return Column(
      children: [
        const DutyWeekdays(),
        // The line around the days runs out at the sides where they go on.
        ClipRect(
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            child: KeyedSubtree(
              key: ValueKey(week),
              child: DutyMonthGrid.week(
                week,
                metrics: DutyGridMetrics.week(
                  context,
                  lines: 2,
                  hasDuties: roster != null,
                ),
                roster: roster ?? DutyRoster.empty,
                today: today,
                chips: CalendarChip.forEntries(entries),
                entriesOn: (day) => [
                  for (final entry in entries)
                    if (entry.includesDay(day)) entry,
                ],
                onDay: onDay,
                addition: (
                  first: plan.day,
                  last: plan.lastDay,
                  name: plan.title.isEmpty ? '새 일정' : plan.title,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
