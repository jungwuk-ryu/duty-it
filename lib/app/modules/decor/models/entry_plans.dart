import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';

/// What the entries of the calendar are to the person whose calendar it is.
abstract final class EntryPlans {
  /// Null for what is none of their plans: an event they did not bookmark, or
  /// the day something only opens. With [keepsToBookmarks] nothing else is in
  /// the calendar.
  static DayPlan? of(CalendarEntry entry, {required bool keepsToBookmarks}) {
    final isTheirs =
        entry.type.isOwn ||
        keepsToBookmarks ||
        (entry.event?.isBookmarked ?? false) ||
        (entry.job?.isBookmarked ?? false);
    if (!isTheirs) return null;
    final kind = switch (entry.type) {
      CalendarEntryType.device => PlanKind.appointment,
      CalendarEntryType.eventDays => PlanKind.event,
      CalendarEntryType.recruitmentEnd ||
      CalendarEntryType.jobDeadline => PlanKind.deadline,
      CalendarEntryType.application => switch (entry.application?.step) {
        null => PlanKind.deadline,
        SelectionStep.interview => PlanKind.interview,
        SelectionStep.documentResult ||
        SelectionStep.finalResult => PlanKind.result,
      },
      CalendarEntryType.firstDay => PlanKind.firstDay,
      CalendarEntryType.recruitmentStart || CalendarEntryType.jobPosted => null,
    };
    return kind == null ? null : (kind: kind, title: entry.title);
  }

  /// All of [day]. A program that goes on for months is on no day of its own.
  static List<DayPlan> on(
    DateTime day,
    Iterable<CalendarEntry> entries, {
    required bool keepsToBookmarks,
  }) => [
    for (final entry in entries)
      if (!entry.isOngoingOn(day))
        ?of(entry, keepsToBookmarks: keepsToBookmarks),
  ];
}
