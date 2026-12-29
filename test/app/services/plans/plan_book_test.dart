import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_reminder.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_device_calendar.dart';
import '../../../helpers/memory_box.dart';

/// Asks with a question of its own, as a system does.
class _Phone extends FakeDeviceCalendar {
  /// What somebody answers. Null where the system no longer asks.
  CalendarPermissionStatus? answer;
  int asked = 0;

  @override
  Future<CalendarPermissionStatus> requestPermissions() async {
    asked++;
    return permission = answer ?? permission;
  }
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('com.dutyit.app/calendars');
  const settingsChannel = MethodChannel(
    'flutter.baseflow.com/permissions/methods',
  );

  late _Phone phone;
  late FakeAppSettings settings;
  late MemoryStorage storage;
  late List<Object?> reminded;
  late int settingsOpened;
  bool? canRemind;

  final dinner = Plan(title: '동기 모임', day: dutyDate('2026-12-24'), start: 1140);
  final trip = Plan(title: '부산', day: dutyDate('2027-01-08'), nights: 1);

  Future<PlanBook> open() async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    return Get.put<PlanBook>(PlanBook(box: box));
  }

  setUp(() {
    Get.reset();
    phone = _Phone();
    settings = FakeAppSettings();
    storage = MemoryStorage();
    reminded = [];
    settingsOpened = 0;
    canRemind = true;
    Get
      ..put<AppSettingsService>(settings)
      ..put(CalendarService(plugin: phone));
    messenger
      ..setMockMethodCallHandler(channel, (call) async {
        reminded.add(call.arguments);
        return canRemind;
      })
      ..setMockMethodCallHandler(settingsChannel, (call) async {
        if (call.method == 'openAppSettings') settingsOpened++;
        return true;
      });
  });

  tearDown(() {
    messenger
      ..setMockMethodCallHandler(channel, null)
      ..setMockMethodCallHandler(settingsChannel, null);
    Get.reset();
  });

  group('into the phone', () {
    test('an hour of a day goes by the clock in Korea', () async {
      final book = await open();
      final change = await book.add(dinner, reminder: PlanReminder.hourBefore);

      final event = phone.events.values.single;
      expect(event.title, '동기 모임');
      expect(event.startDate, DateTime.utc(2026, 12, 24, 10));
      expect(event.endDate, DateTime.utc(2026, 12, 24, 11));
      expect(event.isAllDay, isFalse);
      expect(event.timeZone, 'Asia/Seoul');
      expect(event.description, isNull);
      expect(reminded, [
        {'event': event.eventId, 'minutes': 60},
      ]);
      expect(change.isOnPhone, isTrue);
      expect(change.lacksReminder, isFalse);
      expect(book.kept.value, isEmpty);
    });

    test('whole days go by the days of the phone', () async {
      final book = await open();
      await book.add(trip, reminder: PlanReminder.eveningBefore);
      final event = phone.events.values.single;
      expect(event.isAllDay, isTrue);
      expect(event.startDate, DateTime(2027, 1, 8));
      // The midnight after the last of them.
      expect(event.endDate, DateTime(2027, 1, 10));
      expect(event.timeZone, isNull);
      expect(reminded, [
        {'event': event.eventId, 'minutes': 4 * 60},
      ]);
    });

    test('what goes on for days is known for good', () async {
      final book = await open();
      await book.add(dinner);
      expect(book.outings, isEmpty);
      await book.add(trip);
      final id = phone.events.values.last.eventId;
      expect(book.outings, {id});
      await pumpEventQueue();
      await Get.delete<PlanBook>(force: true);
      expect((await open()).outings, {id});
    });

    test('it is taken back again', () async {
      final book = await open();
      final change = await book.add(dinner);
      expect(reminded, isEmpty);
      await change.undo();
      expect(phone.events, isEmpty);
      // Somebody was quicker in the calendar itself.
      await change.undo();
    });

    test('says when the reminder could not be set', () async {
      final book = await open();
      for (final answer in [false, null]) {
        canRemind = answer;
        final change = await book.add(
          dinner,
          reminder: PlanReminder.hourBefore,
        );
        expect(change.isOnPhone, isTrue);
        expect(change.lacksReminder, isTrue);
      }
      messenger.setMockMethodCallHandler(channel, null);
      final change = await book.add(dinner, reminder: PlanReminder.hourBefore);
      expect(change.lacksReminder, isTrue);
    });

    test('has the calendar it went into shown', () async {
      settings.includeDeviceEvents.value = false;
      settings.hiddenDeviceCalendars.value = ['family', 'personal'];
      final book = await open();
      await book.add(dinner);
      expect(settings.includeDeviceEvents.value, isTrue);
      expect(settings.hiddenDeviceCalendars.value, ['family']);
    });

    test('goes to the calendar picked last, as long as it is there', () async {
      phone.calendars = [
        ...phone.calendars,
        const Calendar(id: 'family', name: '가족', readOnly: false),
        const Calendar(id: 'holidays', name: '공휴일', readOnly: true),
      ];
      var book = await open();
      await book.look();
      expect(book.calendars.value.map((one) => one.id), ['personal', 'family']);
      expect(book.calendar?.id, 'personal');
      book.pickCalendar('family');
      await pumpEventQueue();

      await Get.delete<PlanBook>(force: true);
      book = await open();
      await book.add(dinner);
      expect(phone.events.values.single.calendarId, 'family');

      phone.calendars = [phone.calendars.first];
      await book.look();
      await book.add(trip);
      expect(phone.events.values.last.calendarId, 'personal');
    });

    test('makes a calendar where the phone has none', () async {
      phone.calendars = [];
      final book = await open();
      await book.add(dinner);
      expect(phone.calendars.single.name, '듀잇');
      expect(phone.events.values.single.calendarId, phone.calendars.single.id);
    });
  });

  group('without the phone', () {
    test('asks once, and keeps it in Duit after a no', () async {
      phone
        ..permission = CalendarPermissionStatus.denied
        ..answer = CalendarPermissionStatus.denied;
      var book = await open();
      await book.look();
      expect(book.access.value, CalendarAccess.unasked);
      final change = await book.add(dinner);
      expect(phone.asked, 1);
      expect(change.isOnPhone, isFalse);
      expect(book.kept.value.values, [dinner]);
      expect(book.access.value, CalendarAccess.refused);

      // Nobody is asked with each of them.
      await book.add(trip);
      expect(phone.asked, 1);
      await pumpEventQueue();
      await Get.delete<PlanBook>(force: true);
      book = await open();
      expect(book.kept.value.values, [dinner, trip]);
      await book.add(dinner);
      expect(phone.asked, 1);
      expect(phone.events, isEmpty);
    });

    test('a yes puts the very first one there', () async {
      phone
        ..permission = CalendarPermissionStatus.denied
        ..answer = CalendarPermissionStatus.granted;
      final book = await open();
      final change = await book.add(dinner);
      expect(change.isOnPhone, isTrue);
      expect(phone.events, hasLength(1));
      expect(book.kept.value, isEmpty);
    });

    test('an iPhone tells whether it was asked', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final book = await open();
      for (final (status, access) in [
        (CalendarPermissionStatus.notDetermined, CalendarAccess.unasked),
        (CalendarPermissionStatus.denied, CalendarAccess.refused),
        (CalendarPermissionStatus.restricted, CalendarAccess.refused),
        // It could not be shown, or taken back again.
        (CalendarPermissionStatus.writeOnly, CalendarAccess.refused),
        (CalendarPermissionStatus.granted, CalendarAccess.allowed),
      ]) {
        phone.permission = status;
        await book.look();
        expect(book.access.value, access, reason: '$status');
      }
      debugDefaultTargetPlatformOverride = null;
    });

    test('a no is taken back in the settings', () async {
      phone
        ..permission = CalendarPermissionStatus.denied
        ..answer = CalendarPermissionStatus.denied;
      final book = await open();
      await book.look();
      // Just said no: that is no moment to be sent to the settings.
      await book.allow();
      expect(settingsOpened, 0);
      await book.allow();
      expect(settingsOpened, 1);

      phone.permission = CalendarPermissionStatus.granted;
      book.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await pumpEventQueue();
      expect(book.access.value, CalendarAccess.allowed);
      expect(book.calendars.value, hasLength(1));
    });

    test('what the phone fails to take stays in Duit', () async {
      final book = await open();
      phone.failCreation = true;
      final change = await book.add(dinner, reminder: PlanReminder.hourBefore);
      expect(change.isOnPhone, isFalse);
      expect(book.kept.value.values, [dinner]);
      await change.undo();
      expect(book.kept.value, isEmpty);
    });
  });

  group('one kept in Duit', () {
    late PlanBook book;
    late String id;

    setUp(() async {
      phone.permission = CalendarPermissionStatus.denied;
      phone.answer = CalendarPermissionStatus.denied;
      book = await open();
      await book.add(dinner);
      id = book.kept.value.keys.single;
    });

    test('is changed, and changed back', () async {
      final change = await book.change(id, trip);
      expect(book.kept.value, {id: trip});
      await change.undo();
      expect(book.kept.value, {id: dinner});
    });

    test('is taken away, and put back', () async {
      final change = book.remove(id);
      expect(book.kept.value, isEmpty);
      await change.undo();
      expect(book.kept.value, {id: dinner});
    });

    test('moves to the phone once that is allowed', () async {
      // Not before.
      var change = await book.change(id, trip, toPhone: true);
      expect(change.isOnPhone, isFalse);
      expect(book.kept.value, {id: trip});

      phone.permission = CalendarPermissionStatus.granted;
      await book.look();
      change = await book.change(id, dinner, toPhone: true);
      expect(change.isOnPhone, isTrue);
      expect(book.kept.value, isEmpty);
      expect(phone.events, hasLength(1));
      await change.undo();
      expect(phone.events, isEmpty);
      expect(book.kept.value, {id: trip});
    });
  });

  test('remembers the reminder of hours and of days apart', () async {
    var book = await open();
    expect(book.reminderFor(isAllDay: false), PlanReminder.hourBefore);
    expect(book.reminderFor(isAllDay: true), PlanReminder.none);
    book.pickReminder(PlanReminder.none, isAllDay: false);
    book.pickReminder(PlanReminder.eveningBefore, isAllDay: true);
    await pumpEventQueue();
    await Get.delete<PlanBook>(force: true);
    book = await open();
    expect(book.reminderFor(isAllDay: false), PlanReminder.none);
    expect(book.reminderFor(isAllDay: true), PlanReminder.eveningBefore);
  });

  test('remembers which clashes somebody knows of', () async {
    var book = await open();
    book
      ..seeClashes(['치과', '학회'])
      ..seeClashes(['치과', '모임']);
    await pumpEventQueue();
    await Get.delete<PlanBook>(force: true);
    book = await open();
    expect(book.seenClashes.value, {'치과', '학회', '모임'});
    // They do not pile up for ever.
    book.seeClashes([for (var i = 0; i < 199; i++) '$i']);
    expect(book.seenClashes.value, hasLength(200));
    expect(book.seenClashes.value, isNot(contains('학회')));
    expect(book.seenClashes.value, containsAll(['모임', '0', '198']));
  });

  test('offers the reminders that are still to come', () {
    List<PlanReminder> at(String now, Plan plan) =>
        PlanReminder.of(plan, now: dutyTime(now));
    expect(at('2026-12-20 12:00', dinner), PlanReminder.values);
    expect(at('2026-12-23 20:00', dinner), [
      PlanReminder.none,
      PlanReminder.hourBefore,
    ]);
    expect(at('2026-12-24 18:00', dinner), [PlanReminder.none]);
    // There is no hour before a whole day.
    expect(at('2026-12-20 12:00', trip), [
      PlanReminder.none,
      PlanReminder.eveningBefore,
    ]);
  });

  test('what it cannot read does no harm', () async {
    storage.saved = {
      'local/plans': {
        'kept': {
          'a': {'title': '', 'day': '2026-12-24'},
          'b': 'x',
          'c': {'title': '치과', 'day': '2026-12-24', 'start': 840},
        },
        'calendar': 7,
        'reminders': {'hours': 'someday', 'days': 'eveningBefore'},
      },
    };
    final book = await open();
    expect(book.kept.value.keys, ['c']);
    expect(book.reminderFor(isAllDay: false), PlanReminder.hourBefore);
    expect(book.reminderFor(isAllDay: true), PlanReminder.eveningBefore);
  });
}
