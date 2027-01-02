import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:flutter/foundation.dart';

/// What somebody without a roster waits for: the next to close of what they
/// bookmarked, a step of an application, or the first day at work.
@immutable
class NextDate {
  const NextDate({
    required this.title,
    required this.label,
    required this.at,
    this.kind,
    this.lastDay,
  });

  final String title;

  /// What is counted down to, in a word.
  final String label;

  /// By Korea's wall clock. A midnight, or the minute before it, stands for
  /// all of the day.
  final DateTime at;

  /// What happens then, where the [title] does not say so.
  final String? kind;

  /// Of several days, on one of which it is.
  final DateTime? lastDay;

  DateTime get day => AppUtils.calendarDay(at);
  bool get isWholeDay => isDateOnly(at);

  /// `채용 마감 · 1월 6일 (수) 18:00`.
  String get detail => [
    ?kind,
    [
      DutyWords.dateWithWeekday(day),
      if (lastDay case final last?) '~ ${DutyWords.dateWithWeekday(last)}',
      if (!isWholeDay) DutyWords.clockOf(at),
    ].join(' '),
  ].join(' · ');

  /// The numbers of what is left at [now]: days, and from the day before on
  /// hours and minutes, where a time is known. Empty for a day that has come.
  List<(int, String)> leftAt(DateTime now) {
    final days = day.difference(AppUtils.calendarDay(now)).inDays;
    final minutes = at.difference(now).inMinutes;
    return !isWholeDay && days < 2 && minutes >= 0
        ? DutyWords.countdown(minutes)
        : days > 0
        ? [(days, '일')]
        : const [];
  }

  /// The first after [now] of what [closes] and of the [known] dates, null
  /// where there is none.
  static NextDate? after(
    DateTime now, {
    required Iterable<(WidgetScheduleItem, WidgetNextDate)> closes,
    required Iterable<CalendarEntry> known,
  }) {
    NextDate? first;
    for (final date in [
      for (final entry in known) ?_ofKnown(entry),
      for (final (item, date) in closes)
        NextDate(
          title: item.title,
          kind: item.isEvent ? '모집 마감' : '채용 마감',
          label: '마감까지',
          at: date.date.at,
        ),
    ]) {
      if (!now.isBefore(date._ends)) continue;
      if (first == null || date._comes.isBefore(first._comes)) first = date;
    }
    return first;
  }

  /// By when it has come, for a day at its end.
  DateTime get _comes => isWholeDay ? day.add(const Duration(days: 1)) : at;

  DateTime get _ends => lastDay?.add(const Duration(days: 1)) ?? _comes;

  /// An appointment of one's own is left out: most are in the phone's calendar,
  /// of which only the month on the screen is known here.
  static NextDate? _ofKnown(CalendarEntry entry) =>
      switch ((entry.type, entry.application)) {
        (CalendarEntryType.firstDay, _) => NextDate(
          title: entry.title,
          label: '출근까지',
          at: entry.startDate,
        ),
        (_, (posting: _, :final step, place: _)) => NextDate(
          title: entry.title,
          label: switch (step) {
            null => '마감까지',
            _ when entry.dayCount > 1 => '첫날까지',
            final step => '${step.shortLabel}까지',
          },
          at: entry.startDate,
          lastDay: entry.dayCount > 1 ? entry.endDay : null,
        ),
        _ => null,
      };
}
