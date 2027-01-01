import 'dart:async';
import 'dart:io';

import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/duty/duty_entry.dart';
import 'package:duty_it/app/core/storage/box_io.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/fake_device_calendar.dart';

class _SlowCalendar extends FakeDeviceCalendar {
  final started = Completer<void>();
  final removed = Completer<Event?>();

  @override
  Future<Event?> getEvent(String id) async {
    if (started.isCompleted) return super.getEvent(id);
    started.complete();
    return removed.future;
  }
}

class _UnavailableCalendar extends FakeDeviceCalendar {
  @override
  Future<Event?> getEvent(String id) async {
    throw const DeviceCalendarException(
      errorCode: DeviceCalendarError.calendarUnavailable,
      message: 'unavailable',
    );
  }
}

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

  group('registration storage', () {
    const name = CalendarService.registeredEventsBoxName;
    late Directory folder;
    LocalBox open() =>
        LocalBox.open(BoxStorage(name, directory: () async => folder));

    setUp(() async {
      folder = await Directory.systemTemp.createTemp('duit-calendar-');
    });
    tearDown(() => folder.delete(recursive: true));

    Future<CalendarSaveResult> save(CalendarService service) =>
        service.addEvent(
          calendarId: 'personal',
          title: '행사',
          id: '42',
          startDate: DateTime.utc(2026, 10, 1),
          endDate: DateTime.utc(2026, 10, 1, 1),
        );

    for (final damaged in [false, true]) {
      test(
        'a 1.6 bookmark registration survives upgrade (damaged: $damaged)',
        () async {
          // 1.6 used the decimal event ID directly, and kept the organizer's
          // URL in the notes. There was no Duit share URL to recognize.
          final plugin = FakeDeviceCalendar();
          final legacyId = await plugin.createEvent(
            calendarId: 'existing',
            title: '행사',
            startDate: DateTime.utc(2026, 10, 1),
            endDate: DateTime.utc(2026, 10, 1, 1),
            description: '주최 기관\nhttps://example.org/programs/123',
          );
          const legacy = '{"42":"saved-1","43":"other-device-event"}';
          final path = '${folder.path}/calendarServiceRegisteredEvents';
          await File('$path.gs').writeAsString(damaged ? '{"42":' : legacy);
          await File('$path.bak').writeAsString(legacy);

          final service = CalendarService(
            plugin: plugin,
            registrations: open(),
          );
          final result = await save(service);
          expect(result.created, isFalse);
          expect(result.eventId, legacyId);
          expect(plugin.createCalls, 1);
          await service.adoptRegistrations({'42': 'siri-42', '44': 'siri-44'});
          final restored = open();
          expect(await restored.initStorage, isTrue);
          expect(restored.read('42'), legacyId);
          expect(restored.read('43'), 'other-device-event');
          expect(restored.read('44'), 'siri-44');
        },
      );
    }

    test('an unreadable box cannot cause a duplicate native save', () async {
      final original = File('${folder.path}/$name.gs');
      await original.writeAsString('{"42":');
      final plugin = FakeDeviceCalendar();
      final service = CalendarService(plugin: plugin, registrations: open());
      await expectLater(save(service), throwsStateError);
      await expectLater(
        service.adoptRegistrations({'42': 'siri-42'}),
        throwsStateError,
      );
      expect(plugin.createCalls, 0);
      expect(await original.readAsString(), '{"42":');
    });

    test(
      'a failed metadata write retries without a second device event',
      () async {
        final plugin = FakeDeviceCalendar();
        final service = CalendarService(plugin: plugin, registrations: open());
        final blocked = await Directory('${folder.path}/$name.tmp').create();
        final result = await save(service);
        expect(result.created, isTrue);
        expect(service.getRegisteredEventId('42'), result.eventId);
        expect((await save(service)).created, isFalse);
        await blocked.delete();
        expect((await save(service)).created, isFalse);
        expect(plugin.createCalls, 1);

        final restored = open();
        expect(await restored.initStorage, isTrue);
        expect(restored.read('42'), result.eventId);
      },
    );

    test('Siri keeps retrying until the pending ID reaches disk', () async {
      final service = CalendarService(registrations: open());
      final blocked = await Directory('${folder.path}/$name.tmp').create();
      Future<void> sync() => service.adoptRegistrations({'42': 'siri-42'});
      await expectLater(sync(), throwsA(isA<FileSystemException>()));
      expect(service.getRegisteredEventId('42'), 'siri-42');
      await expectLater(sync(), throwsA(isA<FileSystemException>()));
      await blocked.delete();
      await sync();

      final restored = open();
      expect(await restored.initStorage, isTrue);
      expect(restored.read('42'), 'siri-42');
    });
  });

  group('a no', () {
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(permissions, null);
    });

    for (final (status, isForGood) in const [
      (CalendarPermissionStatus.granted, false),
      (CalendarPermissionStatus.notDetermined, false),
      (CalendarPermissionStatus.denied, true),
    ]) {
      test('to an iPhone at ${status.name} is one for good: $isForGood', () {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        final phone = FakeDeviceCalendar()..permission = status;
        expect(
          CalendarService(plugin: phone).isRefusedForGood(),
          completion(isForGood),
        );
      });
    }

    for (final (status, asksAgain, isForGood) in const [
      (CalendarPermissionStatus.granted, false, false),
      (CalendarPermissionStatus.denied, true, false),
      (CalendarPermissionStatus.denied, false, true),
    ]) {
      test('to an Android at ${status.name} that asks '
          '${asksAgain ? 'again' : 'no more'} is one for good: $isForGood', () {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        messenger.setMockMethodCallHandler(
          permissions,
          (call) async => asksAgain,
        );
        final phone = FakeDeviceCalendar()..permission = status;
        expect(
          CalendarService(plugin: phone).isRefusedForGood(),
          completion(isForGood),
        );
      });
    }
  });

  test('service methods can read storage immediately after registration', () {
    final service = Get.put(CalendarService());

    expect(() => service.isRegistered('event-1'), returnsNormally);
    expect(service.isRegistered('event-1'), isFalse);
    expect(service.getRegisteredEventId('event-1'), isNull);
  });

  test(
    'unknown registration formats survive display and save attempts',
    () async {
      final box = LocalBox(CalendarService.registeredEventsBoxName);
      final record = {'deviceId': 'newer-format'};
      await box.write('42', record);
      final plugin = FakeDeviceCalendar();
      final service = CalendarService(plugin: plugin);

      expect(service.getRegisteredEventId('42'), isNull);
      await expectLater(
        service.addEvent(
          calendarId: 'personal',
          title: '행사',
          id: '42',
          startDate: DateTime.utc(2026, 10, 1),
          endDate: DateTime.utc(2026, 10, 1, 1),
        ),
        throwsFormatException,
      );
      await expectLater(
        service.adoptRegistrations({'42': 'from-siri'}),
        throwsFormatException,
      );
      expect(plugin.createCalls, 0);
      expect(box.read<Object>('42'), record);
    },
  );

  test('a late lookup cannot remove a newly adopted Siri ID', () async {
    final plugin = _SlowCalendar();
    final service = CalendarService(plugin: plugin);
    await service.adoptRegistrations({'42': 'old-id'});
    final lookup = service.findRegisteredEventId('42');
    await plugin.started.future;
    final sync = service.adoptRegistrations({'42': 'from-siri'});
    await pumpEventQueue();
    plugin.removed.complete(null);
    await lookup;
    await sync;
    expect(service.getRegisteredEventId('42'), 'from-siri');
  });

  test('a temporary plugin error leaves the Siri sync pending', () async {
    final service = CalendarService(plugin: _UnavailableCalendar());
    await service.adoptRegistrations({'42': 'old-id'});
    await expectLater(
      service.adoptRegistrations({'41': 'first', '42': 'from-siri'}),
      throwsA(isA<DeviceCalendarException>()),
    );
    expect(service.getRegisteredEventId('42'), 'old-id');
    expect(service.getRegisteredEventId('41'), isNull);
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
        Calendar(id: 'duties', name: '듀잇 근무', readOnly: false),
      ];
    expect(
      (await CalendarService(
        plugin: plugin,
      ).getWritableCalendars()).map((c) => c.id),
      ['primary', 'work'],
    );
  });

  test('the duties the app wrote are no appointments', () async {
    final plugin = FakeDeviceCalendar();
    for (final (title, description) in [
      ('나이트', DutyEntry.note),
      ('회식', null),
      ('엄마 생신', '케이크 찾기'),
    ]) {
      await plugin.createEvent(
        calendarId: 'duties',
        title: title,
        startDate: DateTime(2026, 12, 9, 18),
        endDate: DateTime(2026, 12, 9, 20),
        description: description,
      );
    }
    final events = await CalendarService(plugin: plugin)
        .retrieveEvents(DateTime(2026, 12), DateTime(2027));
    expect(events.map((event) => event.title), ['회식', '엄마 생신']);
  });

  test('what was called off is no appointment', () async {
    final plugin = FakeDeviceCalendar();
    for (final status in EventStatus.values) {
      plugin.events[status.name] = Event(
        eventId: status.name,
        instanceId: status.name,
        calendarId: 'personal',
        title: status.name,
        startDate: DateTime(2026, 12, 9, 18),
        endDate: DateTime(2026, 12, 9, 20),
        isAllDay: false,
        availability: EventAvailability.busy,
        status: status,
        isRecurring: false,
      );
    }
    final events = await CalendarService(plugin: plugin)
        .retrieveEvents(DateTime(2026, 12), DateTime(2027));
    expect(
      events.map((event) => event.status),
      unorderedEquals([
        for (final status in EventStatus.values)
          if (status != EventStatus.canceled) status,
      ]),
    );
  });

  test('an Android tells which calendars are switched off', () async {
    final service = CalendarService(
      plugin: FakeDeviceCalendar()
        ..calendars = const [
          Calendar(id: 'off', name: '병동', readOnly: false, hidden: true),
          Calendar(id: 'on', name: '개인', readOnly: false),
        ],
    );
    expect(await service.hiddenCalendars(), {'off'});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(await service.hiddenCalendars(), isEmpty);
  });
}
