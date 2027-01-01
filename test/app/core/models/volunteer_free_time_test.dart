import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A Sunday.
  final today = DateTime.utc(2026, 12, 27);
  DateTime ahead(int days) => today.add(Duration(days: days));
  const none = VolunteerFreeTime();
  const weekend = {Weekday.saturday, Weekday.sunday};

  test('the days to pick from are four whole weeks', () {
    final days = VolunteerFreeTime.daysAhead(today);
    expect(days.first, today);
    expect(days.last, DateTime.utc(2027, 1, 23));
    for (final weekday in Weekday.values) {
      expect(days.where((day) => Weekday.of(day) == weekday), hasLength(4));
    }
  });

  test('a day goes in and out by itself', () {
    final one = none.toggling(ahead(6), today: today);
    expect(one.days, {ahead(6)});
    expect(one.weekdays, isEmpty);
    expect(one.toggling(ahead(6), today: today), none);
  });

  test('a day that is over stays out', () {
    final free = VolunteerFreeTime(days: {today, ahead(6)});
    expect(
      free.toggling(today, today: ahead(1)),
      VolunteerFreeTime(days: {ahead(6)}),
    );
    expect(none.toggling(today, today: ahead(1)), none);
  });

  test('a day of every week ahead is that day of the week', () {
    var free = none;
    for (final days in [6, 13, 20]) {
      free = free.toggling(ahead(days), today: today);
    }
    expect(free.days, hasLength(3));
    free = free.toggling(ahead(27), today: today);
    expect(free, const VolunteerFreeTime(weekdays: {Weekday.saturday}));
    expect(free.covered(today), {ahead(6), ahead(13), ahead(20), ahead(27)});
  });

  test('a day taken out of every week leaves the others', () {
    const saturdays = VolunteerFreeTime(weekdays: {Weekday.saturday});
    expect(
      saturdays.toggling(ahead(6), today: today),
      VolunteerFreeTime(days: {ahead(13), ahead(20), ahead(27)}),
    );
    // Sundays then are no longer every Sunday to the server, but days.
    final both = const VolunteerFreeTime(weekdays: weekend)
        .toggling(ahead(6), today: today);
    expect(both.weekdays, isEmpty);
    expect(both.days, hasLength(7));
    expect(both.coversEvery({Weekday.sunday}, today: today), isTrue);
    expect(both.coversEvery(weekend, today: today), isFalse);
  });

  test('days of the week go in together, and out once all are in', () {
    final some = none.toggling(ahead(6), today: today);
    final all = some.togglingWeekdays(weekend, today: today);
    expect(all, const VolunteerFreeTime(weekdays: weekend));
    expect(all.togglingWeekdays(weekend, today: today), none);
    expect(none.coversEvery(weekend, today: today), isFalse);
  });

  test('hours stay as the days change', () {
    final free = none
        .togglingTime(VolunteerTimeSlot.evening)
        .toggling(ahead(1), today: today)
        .togglingWeekdays(weekend, today: today);
    expect(free.timeSlots, {VolunteerTimeSlot.evening});
  });

  test('every day and every hour are any', () {
    const free = VolunteerFreeTime(
      weekdays: {...Weekday.values},
      timeSlots: {...VolunteerTimeSlot.values},
    );
    expect(free.asksDays, isFalse);
    expect(free.asksTime, isFalse);
    expect(free.asksAnything, isFalse);
  });

  test('days that are over are let go, and the rest stays', () {
    final free = VolunteerFreeTime(
      days: {today, ahead(6)},
      timeSlots: const {VolunteerTimeSlot.morning},
    );
    expect(free.since(today), same(free));
    expect(
      free.since(ahead(1)),
      VolunteerFreeTime(
        days: {ahead(6)},
        timeSlots: const {VolunteerTimeSlot.morning},
      ),
    );
    expect(free.since(ahead(7)).asksDays, isFalse);
  });
}
