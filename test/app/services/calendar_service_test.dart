import 'package:device_calendar_plus/device_calendar_plus.dart';

import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import '../../helpers/fake_device_calendar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await LocalBox.init(CalendarService.registeredEventsBoxName);
  });

  setUp(() async {
    Get.reset();
    await LocalBox(CalendarService.registeredEventsBoxName).erase();
  });

  tearDown(Get.reset);

  test('service methods can read storage immediately after registration', () {
    final service = Get.put(CalendarService());

    expect(() => service.isRegistered('event-1'), returnsNormally);
    expect(service.isRegistered('event-1'), isFalse);
    expect(service.getRegisteredEventId('event-1'), isNull);
  });

  test(
    'manual save uses the selected calendar and blocks duplicate writes',
    () async {
      final plugin = FakeDeviceCalendar();
      final service = CalendarService(plugin: plugin);
      Future<CalendarSaveResult> save() => service.addEvent(
        calendarId: 'work',
        title: '행사',
        id: '42',
        startDate: DateTime.utc(2026, 10, 1),
        endDate: DateTime.utc(2026, 10, 1, 1),
        description: 'https://www.dutyit.net/events/42',
      );

      final results = await Future.wait([save(), save()]);
      expect(plugin.createCalls, 1);
      expect(results.map((r) => r.created), [true, false]);
      expect(plugin.events.values.single.calendarId, 'work');
      expect(plugin.events.values.single.timeZone, 'Asia/Seoul');
      expect(service.revision.value, 1);

      plugin.events
          .clear(); // Deleted outside DuIt: allow the user to save again.
      expect((await save()).created, isTrue);
      expect(plugin.createCalls, 2);
    },
  );

  test('failed calendar write is not marked as saved', () async {
    final service = CalendarService(
      plugin: FakeDeviceCalendar()..failCreation = true,
    );
    await expectLater(
      service.addEvent(
        calendarId: 'personal',
        title: '행사',
        id: '42',
        startDate: DateTime.utc(2026, 10, 1),
        endDate: DateTime.utc(2026, 10, 1, 1),
      ),
      throwsStateError,
    );
    expect(service.isRegistered('42'), isFalse);
    expect(service.revision.value, 0);
  });

  test('an event is read again once it closes, or was gone already', () async {
    final plugin = FakeDeviceCalendar();
    final service = CalendarService(plugin: plugin);
    final saved = await service.addEvent(
      calendarId: 'personal',
      title: '행사',
      id: '42',
      startDate: DateTime.utc(2026, 10, 1),
      endDate: DateTime.utc(2026, 10, 1, 1),
    );
    final before = service.revision.value;

    final shown = service.showEventModal(saved.eventId);
    await pumpEventQueue();
    expect(plugin.shown, [saved.eventId]);
    expect(service.revision.value, before);
    // The user may have moved or removed it there.
    plugin.closeEvent();
    await shown;
    expect(service.revision.value, before + 1);

    plugin.events.clear();
    await expectLater(
      service.showEventModal(saved.eventId),
      throwsA(isA<DeviceCalendarException>()),
    );
    expect(service.revision.value, before + 2);
  });

  test('calendar picker excludes read-only and hidden calendars', () async {
    final plugin = FakeDeviceCalendar()
      ..calendars = const [
        Calendar(id: 'holidays', name: '공휴일', readOnly: true),
        Calendar(id: 'hidden', name: '숨김', readOnly: false, hidden: true),
        Calendar(id: 'work', name: '업무', readOnly: false),
        Calendar(id: 'primary', name: '기본', readOnly: false, isPrimary: true),
      ];
    expect(
      (await CalendarService(
        plugin: plugin,
      ).getWritableCalendars()).map((c) => c.id),
      ['primary', 'work'],
    );
  });
}
