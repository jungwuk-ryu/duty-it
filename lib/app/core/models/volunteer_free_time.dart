import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:flutter/foundation.dart';

/// When a person can volunteer: on certain days or on some days of every
/// week, and in which parts of the day.
@immutable
class VolunteerFreeTime {
  const VolunteerFreeTime({
    this.days = const {},
    this.weekdays = const {},
    this.timeSlots = const {},
  });

  /// How many days there are to pick from: four whole weeks from today.
  static const int reach = 28;

  static List<DateTime> daysAhead(DateTime today) => [
    for (var ahead = 0; ahead < reach; ahead++)
      today.add(Duration(days: ahead)),
  ];

  /// Calendar days, held at midnight UTC. Empty while it is about [weekdays].
  final Set<DateTime> days;

  /// Days of every week.
  final Set<Weekday> weekdays;
  final Set<VolunteerTimeSlot> timeSlots;

  /// Whether it is about days at all. Every day of the week is any day.
  bool get asksDays =>
      days.isNotEmpty ||
      (weekdays.isNotEmpty && weekdays.length < Weekday.values.length);

  /// Whether it is about parts of the day. All of them are any.
  bool get asksTime =>
      timeSlots.isNotEmpty &&
      timeSlots.length < VolunteerTimeSlot.values.length;

  bool get asksAnything => asksDays || asksTime;

  /// The days ahead that it covers.
  Set<DateTime> covered(DateTime today) => {
    for (final day in daysAhead(today))
      if (days.contains(day) || weekdays.contains(Weekday.of(day))) day,
  };

  /// Takes [day] in or out, and leaves every other day as it was. The same
  /// day of every week ahead is that day of the week. A day that is over
  /// stays out.
  VolunteerFreeTime toggling(DateTime day, {required DateTime today}) {
    if (day.isBefore(today)) return since(today);
    final next = covered(today);
    if (!next.remove(day)) next.add(day);
    return _covering(next, today);
  }

  /// Takes [weekdays] in, or out where all of them are in, and leaves every
  /// other day as it was.
  VolunteerFreeTime togglingWeekdays(
    Set<Weekday> weekdays, {
    required DateTime today,
  }) {
    final next = covered(today);
    final these = {
      for (final day in daysAhead(today))
        if (weekdays.contains(Weekday.of(day))) day,
    };
    return _covering(
      next.containsAll(these) ? next.difference(these) : next.union(these),
      today,
    );
  }

  /// Whether every day ahead that falls on [weekdays] is in.
  bool coversEvery(Set<Weekday> weekdays, {required DateTime today}) {
    final covered = this.covered(today);
    return daysAhead(today)
        .where((day) => weekdays.contains(Weekday.of(day)))
        .every(covered.contains);
  }

  VolunteerFreeTime _covering(Set<DateTime> days, DateTime today) {
    final weekdays = {for (final day in days) Weekday.of(day)};
    final isWeekly =
        days.length * Weekday.values.length == weekdays.length * reach;
    return VolunteerFreeTime(
      days: isWeekly ? const {} : days,
      weekdays: isWeekly ? weekdays : const {},
      timeSlots: timeSlots,
    );
  }

  VolunteerFreeTime togglingTime(VolunteerTimeSlot slot) => VolunteerFreeTime(
    days: days,
    weekdays: weekdays,
    timeSlots: timeSlots.contains(slot)
        ? timeSlots.difference({slot})
        : {...timeSlots, slot},
  );

  /// The same without the days that are over.
  VolunteerFreeTime since(DateTime today) =>
      days.any((day) => day.isBefore(today))
      ? VolunteerFreeTime(
          days: {
            for (final day in days)
              if (!day.isBefore(today)) day,
          },
          weekdays: weekdays,
          timeSlots: timeSlots,
        )
      : this;

  @override
  bool operator ==(Object other) =>
      other is VolunteerFreeTime &&
      setEquals(other.days, days) &&
      setEquals(other.weekdays, weekdays) &&
      setEquals(other.timeSlots, timeSlots);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(days),
    Object.hashAllUnordered(weekdays),
    Object.hashAllUnordered(timeSlots),
  );
}
