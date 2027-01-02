import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_entry_card.dart';
import 'package:flutter_test/flutter_test.dart';

dcp.Event _deviceEvent(DateTime start, DateTime end, {bool allDay = false}) =>
    dcp.Event(
      eventId: 'device-1',
      instanceId: 'device-1@0',
      calendarId: 'personal',
      title: '치과',
      startDate: start,
      endDate: end,
      isAllDay: allDay,
      availability: dcp.EventAvailability.busy,
      status: dcp.EventStatus.confirmed,
      isRecurring: false,
    );

CalendarEntry _on(CalendarEntryType type, String title, {int hour = 9}) =>
    CalendarEntry(
      type: type,
      title: title,
      startDate: DateTime.utc(2026, 12, 10, hour),
      endDate: DateTime.utc(2026, 12, 10, hour),
    );

void main() {
  group('an event', () {
    final event = Event.fromJson({
      'id': 1,
      'title': '겨울 봉사',
      'startAt': '2026-12-12T00:30:00+09:00',
      'endAt': '2026-12-12T12:00:00',
      'recruitmentStartAt': '2026-12-01T09:00:00',
      'recruitmentEndAt': '2026-12-08T18:00:00',
    });

    test('marks the days it runs and when applications open and close', () {
      final entries = CalendarEntry.forEvent(event);

      expect(entries.map((entry) => entry.type), [
        CalendarEntryType.eventDays,
        CalendarEntryType.recruitmentStart,
        CalendarEntryType.recruitmentEnd,
      ]);
      expect(entries.map((entry) => entry.event), everyElement(same(event)));
      final days = entries.first;
      // Half past midnight in Seoul is still that day, wherever the device is.
      expect(days.startDate, DateTime.utc(2026, 12, 12, 0, 30));
      expect(days.endDate, DateTime.utc(2026, 12, 12, 12));
      expect(days.startDay, DateTime.utc(2026, 12, 12));
      expect(entries[1].startDate, DateTime.utc(2026, 12, 1, 9));
      expect(entries[2].startDate, DateTime.utc(2026, 12, 8, 18));
    });

    test('leaves out the dates turned off', () {
      expect(
        CalendarEntry.forEvent(event, eventDays: false).map((e) => e.type),
        [CalendarEntryType.recruitmentStart, CalendarEntryType.recruitmentEnd],
      );
      expect(
        CalendarEntry.forEvent(event, recruitment: false).map((e) => e.type),
        [CalendarEntryType.eventDays],
      );
    });

    test('with applications open for one day is marked by its deadline', () {
      final entries = CalendarEntry.forEvent(
        Event.fromJson({
          'id': 2,
          'recruitmentStartAt': '2026-12-08T09:00:00',
          'recruitmentEndAt': '2026-12-08T18:00:00',
        }),
      );

      expect(entries.single.type, CalendarEntryType.recruitmentEnd);
    });

    test('without a sensible end is drawn on its first day', () {
      for (final end in [null, '2026-12-11T10:00:00']) {
        final days = CalendarEntry.forEvent(
          Event.fromJson({
            'id': 3,
            'startAt': '2026-12-12T10:00:00',
            'endAt': ?end,
          }),
        ).single;

        expect(days.endDate, days.startDate);
        expect(days.dayCount, 1);
      }
    });

    CalendarEntry days(String end, {bool isBookmarked = true}) =>
        CalendarEntry.forEvent(
          Event.fromJson({
            'id': 4,
            'startAt': '2026-12-01T00:00:00',
            'endAt': end,
            'isBookmarked': isBookmarked,
          }),
        ).single;

    test('over a week is a program, marked on its first day alone', () {
      final week = days('2026-12-07T23:59:00');
      expect(week.isProgram, isFalse);
      expect(week.lastDrawnDay, DateTime.utc(2026, 12, 7));

      final program = days('2026-12-09T23:59:00');
      expect(program.isProgram, isTrue);
      expect(program.lastDrawnDay, DateTime.utc(2026, 12, 1));
      expect(program.isOngoingOn(DateTime.utc(2026, 12, 1)), isFalse);
      expect(program.isOngoingOn(DateTime.utc(2026, 12, 5)), isTrue);
      expect(program.isOngoingOn(DateTime.utc(2026, 12, 10)), isFalse);
    });

    test('over three days is one already where nobody bookmarked it', () {
      final meeting = days('2026-12-03T18:00:00', isBookmarked: false);
      expect(meeting.lastDrawnDay, DateTime.utc(2026, 12, 3));
      final internship = days('2026-12-04T18:00:00', isBookmarked: false);
      expect(internship.lastDrawnDay, DateTime.utc(2026, 12, 1));
      expect(internship.isOngoingOn(DateTime.utc(2026, 12, 4)), isTrue);
    });

    test(
      'goes on only for those who are part of it once nobody else can be',
      () {
        CalendarEntry activity({required bool isBookmarked}) =>
            CalendarEntry.forEvent(
              Event.fromJson({
                'id': 5,
                'startAt': '2026-12-01T00:00:00',
                'endAt': '2027-06-30T23:59:00',
                'recruitmentEndAt': '2026-12-13T23:59:00',
                'isBookmarked': isBookmarked,
              }),
              recruitment: false,
            ).single;

        final others = activity(isBookmarked: false);
        expect(others.isOngoingOn(DateTime.utc(2026, 12, 13)), isTrue);
        expect(others.isOngoingOn(DateTime.utc(2026, 12, 14)), isFalse);
        expect(others.includesDay(DateTime.utc(2026, 12, 14)), isFalse);
        final own = activity(isBookmarked: true);
        expect(own.isOngoingOn(DateTime.utc(2027, 6, 30)), isTrue);

        String told(DateTime today) => entryDetailText(own, today: today);
        expect(told(DateTime.utc(2026, 12, 13)), '6월 30일까지');
        expect(told(DateTime.utc(2026, 12, 14)), '모집 마감 · 활동 6월 30일까지');
      },
    );

    test('keeps the same key for the same date across loads', () {
      final first = CalendarEntry.forEvent(event);
      final again = CalendarEntry.forEvent(event);

      expect(again.map((e) => e.key), first.map((e) => e.key));
      expect(first.map((e) => e.key).toSet(), hasLength(3));
    });
  });

  group('a job posting', () {
    final job = JobPosting(
      id: 7,
      title: '병동 간호사',
      companyName: '듀잇병원',
      postedAt: DateTime(2026, 12, 1),
      expiresAt: DateTime(2026, 12, 15, 23, 59),
    );

    test('marks when it went up and when it closes', () {
      final entries = CalendarEntry.forJob(job);

      expect(entries.map((entry) => entry.type), [
        CalendarEntryType.jobPosted,
        CalendarEntryType.jobDeadline,
      ]);
      expect(entries.map((entry) => entry.job), everyElement(same(job)));
      expect(entries.first.startDay, DateTime.utc(2026, 12, 1));
      expect(entries.last.startDate, DateTime.utc(2026, 12, 15, 23, 59));
    });

    test('closing the day it went up is marked by its deadline', () {
      final entries = CalendarEntry.forJob(
        job.copyWith(
          postedAt: DateTime(2026, 12, 15, 9),
          expiresAt: DateTime(2026, 12, 15, 18),
        ),
      );

      expect(entries.single.type, CalendarEntryType.jobDeadline);
    });

    test('open until filled is marked when it went up', () {
      final entries = CalendarEntry.forJob(job.copyWith(expiresAt: null));

      expect(entries.single.type, CalendarEntryType.jobPosted);
    });

    test('closing at an instant falls on its Korean day', () {
      final entries = CalendarEntry.forJob(
        job.copyWith(expiresAt: DateTime.utc(2026, 12, 14, 15)),
      );

      expect(entries.last.startDay, DateTime.utc(2026, 12, 15));
    });
  });

  group("an event of the device's calendar", () {
    test('all day ends on its last day, not the midnight after it', () {
      final two = CalendarEntry.forDeviceEvent(
        _deviceEvent(
          DateTime(2026, 12, 12),
          DateTime(2026, 12, 14),
          allDay: true,
        ),
      );
      final one = CalendarEntry.forDeviceEvent(
        _deviceEvent(
          DateTime(2026, 12, 12),
          DateTime(2026, 12, 13),
          allDay: true,
        ),
      );

      expect(two.type, CalendarEntryType.device);
      expect(two.endDay, DateTime.utc(2026, 12, 13));
      expect(two.dayCount, 2);
      expect(one.dayCount, 1);
    });

    test('that repeats opens on the day it was tapped, not its first', () {
      final entry = CalendarEntry.forDeviceEvent(
        _deviceEvent(DateTime(2026, 12, 12, 10), DateTime(2026, 12, 12, 11)),
      );

      expect(entry.deviceEventId, 'device-1@0');
    });

    test('at set times keeps its end', () {
      final overnight = CalendarEntry.forDeviceEvent(
        _deviceEvent(DateTime(2026, 12, 12, 22), DateTime(2026, 12, 13, 1)),
      );

      expect(overnight.endDate, DateTime(2026, 12, 13, 1));
      expect(overnight.dayCount, 2);
    });

    test('that is over at midnight is not on the day after', () {
      final late = CalendarEntry.forDeviceEvent(
        _deviceEvent(DateTime(2026, 12, 12, 22), DateTime(2026, 12, 13)),
      );
      final nothing = CalendarEntry.forDeviceEvent(
        _deviceEvent(DateTime(2026, 12, 12), DateTime(2026, 12, 12)),
      );

      expect(late.dayCount, 1);
      expect(late.isAllDay, isFalse);
      expect(nothing.dayCount, 1);
    });
  });

  group('an appointment in Duit', () {
    CalendarEntry entry({int nights = 0, int? start, int? end}) =>
        CalendarEntry.forPlan(
          'one',
          Plan(
            title: '치과',
            day: DateTime.utc(2026, 12, 24),
            nights: nights,
            start: start,
            end: end,
          ),
        );

    test('is one of my own, known before the month has loaded', () {
      final plan = entry(start: 15 * 60);
      expect(plan.type.isOwn, isTrue);
      expect(plan.isKnown, isTrue);
      expect(plan.planId, 'one');
      expect(plan.key, contains('one'));
    });

    test('takes its days, and not the one after', () {
      expect(entry().isAllDay, isTrue);
      expect(entry().dayCount, 1);
      expect(entry(nights: 2).isAllDay, isTrue);
      expect(entry(nights: 2).endDay, DateTime.utc(2026, 12, 26));
      // It goes on until nobody said when.
      final trip = entry(nights: 1, start: 19 * 60);
      expect(trip.isAllDay, isFalse);
      expect(trip.endDay, DateTime.utc(2026, 12, 25));
    });

    test('has the end somebody gave it, and no other', () {
      final open = entry(start: 19 * 60);
      expect(open.endDate, open.startDate);
      final evening = entry(start: 19 * 60, end: 24 * 60);
      expect(evening.dayCount, 1);
      final night = entry(start: 22 * 60, end: 25 * 60);
      expect(night.endDate, DateTime.utc(2026, 12, 25, 1));
      expect(night.dayCount, 2);
    });
  });

  test('a day lists its entries by kind, then by time', () {
    final entries = [
      _on(CalendarEntryType.eventDays, '오후 행사', hour: 15),
      _on(CalendarEntryType.jobDeadline, '공고', hour: 0),
      _on(CalendarEntryType.eventDays, '오전 행사'),
      _on(CalendarEntryType.recruitmentEnd, '마감', hour: 23),
    ]..sort(CalendarEntry.compareInDay);

    expect(entries.map((entry) => entry.title), ['마감', '오전 행사', '오후 행사', '공고']);
  });

  test('the agenda groups a day by kind, with ongoing programs last', () {
    final day = DateTime.utc(2026, 12, 10);
    final ongoing = CalendarEntry(
      type: CalendarEntryType.eventDays,
      title: '겨울 봉사학기',
      startDate: DateTime.utc(2026, 12, 1),
      endDate: DateTime.utc(2026, 12, 31),
    );
    final starting = CalendarEntry(
      type: CalendarEntryType.eventDays,
      title: '새 학기',
      startDate: day,
      endDate: DateTime.utc(2027, 1, 20),
    );
    final sections = CalendarAgendaSection.forDay(day, [
      _on(CalendarEntryType.recruitmentEnd, '봉사자 모집', hour: 18),
      _on(CalendarEntryType.eventDays, '세미나'),
      ongoing,
      starting,
      for (var i = 0; i < 5; i++) _on(CalendarEntryType.jobDeadline, '공고 $i'),
    ]);

    expect(sections.map((section) => section.key), [
      'recruitmentEnd',
      'eventDays',
      'jobDeadline',
      'ongoing',
    ]);
    expect(sections[0].limit, isNull);
    // A program starting today is one of the day's events.
    expect(sections[1].entries.map((entry) => entry.title), ['세미나', '새 학기']);
    expect(sections[2].entries, hasLength(5));
    expect(sections[2].limit, CalendarAgendaSection.jobLimit);
    expect(sections[3].label, '진행 중인 행사');
    expect(sections[3].tone, CalendarTone.event);
    expect(sections[3].entries.single, same(ongoing));
    expect(sections[3].limit, CalendarAgendaSection.ongoingLimit);
  });
}
