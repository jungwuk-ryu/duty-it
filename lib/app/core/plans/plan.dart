import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

/// An appointment of one's own, by Korea's wall clock.
@immutable
class Plan {
  const Plan({
    required this.title,
    required this.day,
    this.nights = 0,
    this.start,
    this.end,
  });

  /// What a calendar has from one time to another, which are exact to the
  /// minute there.
  factory Plan.lasting(
    String title, {
    required DateTime from,
    required DateTime to,
    bool isAllDay = false,
  }) {
    final day = AppUtils.calendarDay(from);
    // What is over at midnight has nothing to do with the day after.
    final end = AppUtils.calendarDay(
      to.isAfter(from) ? to.subtract(const Duration(minutes: 1)) : from,
    );
    final last = isAllDay || to.difference(from) > oneNight ? end : day;
    return Plan(
      title: title,
      day: day,
      nights: last.difference(day).inDays,
      start: isAllDay ? null : from.difference(day).inMinutes,
      end: isAllDay ? null : to.difference(last).inMinutes,
    );
  }

  /// Reads what [toValue] gave, null for anything else.
  static Plan? fromValue(Map<String, dynamic> value) {
    final day = switch (value['day']) {
      final String text => DateTime.tryParse('${text}T00:00:00Z'),
      _ => null,
    };
    final title = value['title'];
    if (day == null || title is! String || title.isEmpty) return null;
    int? minutes(String name) => value[name] is int ? value[name] as int : null;
    return Plan(
      title: title,
      day: day,
      nights: minutes('nights') ?? 0,
      start: minutes('start'),
      end: minutes('end'),
    );
  }

  final String title;

  /// Its first day, a midnight in UTC.
  final DateTime day;

  /// How many nights it goes on for: none on a day of its own.
  final int nights;

  /// Minutes after the midnight [day] begins with, null where it takes whole
  /// days.
  final int? start;

  /// Minutes after the midnight the last day begins with, beyond 24 hours
  /// where it goes on into the night. Null where nobody said.
  final int? end;

  /// As many nights as it can go on for.
  static const maxNights = 14;

  /// What is over sooner belongs to the day it begins on, even past midnight.
  static const oneNight = Duration(hours: 12);

  bool get isAllDay => start == null;

  DateTime get lastDay => DutyRoster.dayAfter(day, nights);

  /// When it begins: with its first day where it takes all of it.
  DateTime get from => day.add(Duration(minutes: start ?? 0));

  /// When it is over, null where nobody said.
  DateTime? get to => switch (end) {
    final end? when !isAllDay => lastDay.add(Duration(minutes: end)),
    _ => null,
  };

  /// When it is over as a calendar has to have it: an hour after it begins
  /// where nobody said, or with the last of its days.
  DateTime get until =>
      to ??
      (isAllDay || nights > 0
          ? DutyRoster.dayAfter(lastDay)
          : from.add(const Duration(hours: 1)));

  Map<String, dynamic> toValue() => {
    'title': title,
    'day': day.toIso8601String().substring(0, 10),
    if (nights > 0) 'nights': nights,
    'start': ?start,
    'end': ?end,
  };

  @override
  bool operator ==(Object other) =>
      other is Plan &&
      other.title == title &&
      other.day == day &&
      other.nights == nights &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(title, day, nights, start, end);

  @override
  String toString() => 'Plan($title, $day +$nights, $start–$end)';
}
