import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/duty/duty_entry.dart';
import 'package:duty_it/app/services/duty/duty_phone_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_device_calendar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DutySpaceFixture fixture;
  late FakeDeviceCalendar phone;
  late DutyPhoneCalendar duties;

  Future<void> open({
    String now = '2026-12-08 12:00',
    String first = '2026-12-01',
    String ids = '',
  }) async {
    fixture = await DutySpaceFixture.open(now: now, first: first, ids: ids);
    phone = fixture.phone;
    duties = fixture.duties;
    addTearDown(closeDutySpace);
  }

  /// `12-5 나이트` for each day of the duty calendar, in order, and `12-5~7`
  /// where one goes on for longer.
  List<String> written() {
    final events =
        [
          for (final event in phone.events.values)
            if (event.calendarId == fixture.store.phoneCalendarId.value) event,
        ]..sort((a, b) {
          final byTime = a.startDate.compareTo(b.startDate);
          return byTime != 0 ? byTime : a.title.compareTo(b.title);
        });
    String last(Event event) {
      final day = event.endDate.subtract(const Duration(minutes: 1));
      return event.isAllDay && day.day != event.startDate.day
          ? '~${day.day}'
          : '';
    }

    return [
      for (final event in events)
        '${event.startDate.month}-${event.startDate.day}${last(event)} '
            '${event.title}',
    ];
  }

  /// Something somebody wrote themselves.
  Future<String> note(String title, {required String calendarId}) =>
      phone.createEvent(
        calendarId: calendarId,
        title: title,
        startDate: DateTime(2026, 12, 9, 18),
        endDate: DateTime(2026, 12, 9, 20),
      );

  void resetCalls() => phone
    ..createCalls = 0
    ..updateCalls = 0
    ..deleteCalls = 0;

  List<int> calls() => [
    phone.createCalls,
    phone.updateCalls,
    phone.deleteCalls,
  ];

  test(
    'writes the roster into a calendar of its own, from this month on',
    () async {
      await open(first: '2026-11-29', ids: 'D D E N O - V');
      await note('엄마 생신', calendarId: 'personal');
      await duties.connect();

      expect(duties.isOn, isTrue);
      expect(duties.status.value, DutyCalendarStatus.written);
      expect(phone.calendars.last.name, '듀잇 근무');
      expect(written(), ['12-1 이브닝', '12-2 나이트', '12-3 오프', '12-5 연차']);
      expect(duties.count.value, 4);
      final night = phone.events.values.firstWhere((it) => it.title == '나이트');
      expect(night.isAllDay, isTrue);
      expect(night.startDate, DateTime(2026, 12, 2));
      expect(night.endDate, DateTime(2026, 12, 3));
      expect(night.availability, EventAvailability.free);
    },
  );

  test('last night still counts on the first of a month', () async {
    await open(now: '2026-12-01 03:00', first: '2026-11-29', ids: 'D N D');
    await duties.connect();
    expect(written(), ['11-29 데이', '11-30 나이트', '12-1 데이']);
  });

  test('does nothing where the phone does not let it', () async {
    await open(ids: 'D');
    phone.permission = CalendarPermissionStatus.denied;
    await duties.connect();
    expect(duties.isOn, isFalse);
    expect(duties.status.value, DutyCalendarStatus.refused);
    expect(phone.calendars, hasLength(1));

    phone.permission = CalendarPermissionStatus.granted;
    await duties.connect();
    expect(duties.isOn, isTrue);
    expect(written(), ['12-1 데이']);
  });

  test('changes only the days that changed', () async {
    await open(ids: 'D E N O');
    await duties.connect();
    resetCalls();
    await duties.update();
    expect(calls(), [0, 0, 0]);

    fixture.store.setDuties({
      dutyDate('2026-12-02'): 'D',
      dutyDate('2026-12-04'): null,
      dutyDate('2026-12-06'): 'E',
    });
    await duties.update();
    expect(written(), ['12-1 데이', '12-2 데이', '12-3 나이트', '12-6 이브닝']);
    expect(calls(), [1, 1, 1]);
  });

  test('sets a month right that is over, where it is in there', () async {
    await open(first: '2026-11-30', ids: 'D E N O');
    await duties.connect();
    fixture.now = dutyTime('2027-01-15 12:00');
    fixture.store.setDuties({
      dutyDate('2026-11-30'): 'E',
      dutyDate('2026-12-01'): 'O',
      dutyDate('2027-01-02'): 'N',
    });
    await duties.update();
    expect(written(), ['12-1 오프', '12-2 나이트', '12-3 오프', '1-2 나이트']);
    expect(duties.count.value, 1);
  });

  test('runs from start to end where that is wanted, in Korea', () async {
    await open(ids: 'D N O');
    await duties.connect();
    fixture.store.saveEntryStyle(
      const DutyEntryStyle(
        naming: DutyEntryName.letter,
        includesDaysOff: false,
        isTimed: true,
      ),
    );
    await duties.update();
    expect(phone.events, hasLength(2));
    final night = phone.events.values.firstWhere((it) => it.title == 'N');
    expect(night.isAllDay, isFalse);
    expect(night.startDate.toUtc(), DateTime.utc(2026, 12, 2, 14));
    expect(night.endDate.toUtc(), DateTime.utc(2026, 12, 2, 22));
    expect(night.timeZone, 'Asia/Seoul');
    expect(night.availability, EventAvailability.busy);

    resetCalls();
    await duties.update();
    expect(calls(), [0, 0, 0]);
  });

  test('puts back what was lost or moved by hand', () async {
    await open(ids: 'D E N');
    await duties.connect();
    final [day, evening, _] = phone.events.keys.toList();
    phone.events.remove(day);
    await phone.updateEvent(
      eventId: evening,
      startDate: DateTime(2026, 12, 3),
      endDate: DateTime(2026, 12, 4),
    );
    await duties.update();
    expect(written(), ['12-1 데이', '12-2 이브닝', '12-3 나이트']);
  });

  test('puts right what was made longer by hand', () async {
    await open(ids: 'D E');
    await duties.connect();
    await phone.updateEvent(
      eventId: phone.events.keys.first,
      endDate: DateTime(2026, 12, 2),
    );
    expect(written(), ['12-1~2 데이', '12-2 이브닝']);
    await duties.update();
    expect(written(), ['12-1 데이', '12-2 이브닝']);
  });

  test('takes away its calendar, and nothing else', () async {
    await open(ids: 'D E');
    await note('엄마 생신', calendarId: 'personal');
    await duties.connect();
    expect(await duties.disconnect(), DutyCalendarRemoval.removed);
    expect(duties.isOn, isFalse);
    expect(duties.status.value, DutyCalendarStatus.off);
    expect([for (final it in phone.calendars) it.id], ['personal']);
    expect(phone.events.values.single.title, '엄마 생신');
  });

  test('leaves what somebody added there by hand', () async {
    await open(ids: 'D E');
    await duties.connect();
    final calendarId = fixture.store.phoneCalendarId.value!;
    await note('회식', calendarId: calendarId);
    await duties.update();
    expect(phone.events, hasLength(3));

    expect(await duties.disconnect(), DutyCalendarRemoval.keptOwnEntries);
    expect(duties.isOn, isFalse);
    expect(phone.calendars, hasLength(2));
    expect(phone.events.values.single.title, '회식');
  });

  test('takes up the calendar an earlier installation left', () async {
    await open(ids: 'D E N O');
    await duties.connect();
    fixture.store
      ..savePhoneCalendar(null)
      ..setDuties({dutyDate('2026-12-02'): 'N', dutyDate('2026-12-04'): null});
    resetCalls();
    await duties.connect();
    expect(phone.calendars, hasLength(2));
    expect(written(), ['12-1 데이', '12-2 나이트', '12-3 나이트']);
    expect(calls(), [0, 1, 1]);
  });

  test(
    'two phones that share a calendar keep the same one of a pair',
    () async {
      await open(ids: 'D');
      await duties.connect();
      final calendarId = fixture.store.phoneCalendarId.value!;
      final event = phone.events.values.single;
      // The other phone knows the calendar by another name.
      for (final id in ['here:b', 'here:a']) {
        phone.events[id] = Event(
          eventId: id,
          instanceId: id,
          calendarId: calendarId,
          title: event.title,
          description: event.description,
          startDate: event.startDate,
          endDate: event.endDate,
          isAllDay: true,
          availability: EventAvailability.free,
          status: EventStatus.confirmed,
          isRecurring: false,
        );
      }
      phone.events.remove(event.eventId);
      await duties.update();
      expect(phone.events.keys, ['here:a']);
    },
  );

  test('stops where somebody deleted the calendar in their app', () async {
    await open(ids: 'D');
    await duties.connect();
    await phone.deleteCalendar(fixture.store.phoneCalendarId.value!);
    await duties.update();
    expect(duties.isOn, isFalse);
    expect(duties.isMissing.value, isTrue);
    expect(phone.calendars, hasLength(1));

    await duties.connect();
    expect(duties.isMissing.value, isFalse);
    expect(written(), ['12-1 데이']);
  });

  test('finds the calendar again where the phone gave it a new id', () async {
    await open(ids: 'D');
    await duties.connect();
    fixture.store.savePhoneCalendar('from-another-phone');
    await duties.update();
    expect(fixture.store.phoneCalendarId.value, phone.calendars.last.id);
    expect(written(), ['12-1 데이']);
  });

  test('goes on the next time where it was cut short', () async {
    await open(ids: 'D E');
    phone.failCreation = true;
    await duties.connect();
    expect(duties.isOn, isTrue);
    expect(duties.status.value, DutyCalendarStatus.failed);

    phone.failCreation = false;
    await duties.update();
    expect(duties.status.value, DutyCalendarStatus.written);
    expect(written(), ['12-1 데이', '12-2 이브닝']);
  });

  test('says so where the phone no longer lets it', () async {
    await open(ids: 'D');
    await duties.connect();
    phone.permission = CalendarPermissionStatus.denied;
    await duties.update();
    expect(duties.status.value, DutyCalendarStatus.refused);
    expect(duties.isOn, isTrue);
    expect(await duties.disconnect(), DutyCalendarRemoval.notAllowed);
    expect(duties.isOn, isFalse);
    expect(phone.events, hasLength(1));
  });

  testWidgets('follows the roster, and looks again on coming back', (
    tester,
  ) async {
    await open(ids: 'D');
    await duties.connect();
    await tester.pump(const Duration(seconds: 2));
    resetCalls();

    // One after the other, as they are painted.
    fixture.store.setDuties({dutyDate('2026-12-02'): 'E'});
    await tester.pump(const Duration(milliseconds: 500));
    fixture.store.setDuties({dutyDate('2026-12-03'): 'N'});
    await tester.pump(const Duration(milliseconds: 500));
    expect(phone.createCalls, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(written(), ['12-1 데이', '12-2 이브닝', '12-3 나이트']);

    phone.events.clear();
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 2));
    expect(written(), hasLength(3));
  });
}
