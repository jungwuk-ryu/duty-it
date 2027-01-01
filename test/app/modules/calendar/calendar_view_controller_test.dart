import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_crashlytics.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/memory_box.dart';

class _Calendar extends CalendarService {
  bool granted = false;
  Completer<bool>? permission;
  bool readable = true;
  List<dcp.Event> events = [];
  final queries = <(DateTime, DateTime)>[];
  final registered = <String, String>{};

  /// Those switched off in the phone's own calendar. Null where it does not
  /// say.
  Set<String>? switchedOff = {};

  @override
  Future<Set<String>> hiddenCalendars() async =>
      switchedOff ?? (throw TypeError());

  @override
  Future<bool> checkPermission() async => permission?.future ?? granted;

  @override
  Future<List<dcp.Event>> retrieveEvents(DateTime start, DateTime end) async {
    queries.add((start, end));
    if (!readable) {
      throw const dcp.DeviceCalendarException(
        errorCode: dcp.DeviceCalendarError.operationFailed,
        message: 'no provider',
      );
    }
    return events;
  }

  @override
  String? getRegisteredEventId(String id) => registered[id];
}

class _Api extends ApiClient {
  @override
  void onInit() {}

  /// The calendars asked for: which, for what month, and whether only
  /// bookmarks.
  final requests = <(String, int, int, bool)>[];
  Future<List<Event>> Function() events = () async => [];
  Future<List<JobPosting>> Function() jobs = () async => [];
  bool answersJobs = true;

  Iterable<(String, int, int, bool)> get eventRequests =>
      requests.where((request) => request.$1 == 'events');

  @override
  Future<RequestResult<List<Event>>> getEventsForCalendar({
    required int year,
    required int month,
    bool bookmarked = true,
  }) async {
    requests.add(('events', year, month, bookmarked));
    return RequestSuccess(await events());
  }

  @override
  Future<RequestResult<List<JobPosting>>> getJobPostingsForCalendar({
    required int year,
    required int month,
    bool bookmarked = false,
  }) async {
    requests.add(('jobs', year, month, bookmarked));
    if (!answersJobs) return RequestFail(null);
    return RequestSuccess(await jobs());
  }
}

dcp.Event _deviceEvent(
  String id,
  String title, {
  String calendarId = 'personal',
}) => dcp.Event(
  eventId: id,
  instanceId: '$id@0',
  calendarId: calendarId,
  title: title,
  startDate: DateTime(2026, 11, 9, 10),
  endDate: DateTime(2026, 11, 9, 11),
  isAllDay: false,
  availability: dcp.EventAvailability.busy,
  status: dcp.EventStatus.confirmed,
  isRecurring: false,
);

/// Waits for [condition], which the calendar's loads, storage included, meet
/// within moments.
Future<void> _until(bool Function() condition) async {
  for (var turn = 0; turn < 200 && !condition(); turn++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final month = DateTime(2026, 11);
  final aOnly = Event(
    id: 1,
    title: 'A 전용 행사',
    startAt: DateTime.utc(2026, 11, 9, 1),
    isBookmarked: true,
  );
  final job = JobPosting(
    id: 7,
    title: '병동 간호사',
    companyName: '듀잇병원',
    postedAt: DateTime(2026, 11, 2),
    expiresAt: DateTime(2026, 11, 20, 23, 59),
    isBookmarked: true,
  );
  late FakeFirebaseAuth auth;
  late FakeAppSettings settings;
  late _Calendar device;
  late _Api api;
  late FakeCrashlytics crashlytics;

  setUpAll(() async {
    crashlytics = await FakeCrashlytics.install();
    for (final name in [
      CalendarService.registeredEventsBoxName,
      'calendarCache',
    ]) {
      await LocalBox.init(name);
    }
  });

  setUp(() async {
    crashlytics.reports.clear();
    await LocalBox('calendarCache').erase();
    auth = FakeFirebaseAuth()..signInAs('A');
    settings = FakeAppSettings();
    Get.put<AppSettingsService>(settings);
    device = _Calendar();
    Get.put<CalendarService>(device);
    api = _Api();
    Get.put<ApiClient>(api);
  });

  tearDown(() async {
    Get.reset();
    await auth.changes.close();
  });

  /// Opens [month] as its page does, once the server has answered.
  Future<CustomCalendarController> open(DateTime month) async {
    final page = CustomCalendarController(month)..init();
    addTearDown(page.dispose);
    await _until(() => page.data.value?.settled ?? false);
    return page;
  }

  test(
    'swiping from January 31 opens February and includes its final day',
    () async {
      final calendar = Get.put(
        CalendarViewController(auth: auth, initialDate: DateTime(2027, 1, 31)),
      );
      final february = calendar.monthForPage(
        CalendarViewController.initPage + 1,
      );
      expect(february, DateTime(2027, 2));
      device.granted = true;
      await calendar.loadMonth(february).drain<void>();
      expect(device.queries.single, (DateTime(2027, 2), DateTime(2027, 3)));
      expect(api.requests, [
        ('events', 2027, 2, true),
        ('jobs', 2027, 2, true),
      ]);
    },
  );

  test('a page loads its own month, whatever day is selected', () async {
    final calendar = Get.put(CalendarViewController(auth: auth));
    final today = DateTime.now();
    final month = DateTime(today.year + 1, today.month);
    calendar.selectDay(month.subtract(const Duration(days: 1)));

    final page = await open(month);

    expect(api.eventRequests.single, ('events', month.year, month.month, true));
    expect(page.selectedDay, DateTime.utc(month.year, month.month));
  });

  test(
    "Duit's events show when the device's calendar cannot be read",
    () async {
      Get.put(CalendarViewController(auth: auth));
      device
        ..granted = true
        ..readable = false;
      api.events = () async => [aOnly];

      final page = await open(month);

      expect(page.entriesOn(DateTime(2026, 11, 9)), hasLength(1));
      expect(crashlytics.reports, [contains('no provider')]);
    },
  );

  testWidgets('an unresponsive device plugin cannot stall the month', (
    tester,
  ) async {
    auth.signInAs(null);
    device.permission = Completer<bool>();
    final calendar = Get.put(CalendarViewController(auth: auth));
    api.events = () async => [aOnly];
    final loading = calendar.loadMonth(month).last;
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    expect((await loading).events.single.id, aOnly.id);
    expect(crashlytics.reports, [contains('TimeoutException')]);
  });

  testWidgets('a month whose postings did not come has failed, not nothing', (
    tester,
  ) async {
    // Debug builds also say so in a snackbar, on an overlay above the
    // navigator as in main.dart.
    await tester.pumpWidget(
      GetMaterialApp(
        builder: (_, child) =>
            Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
        home: const SizedBox(),
      ),
    );
    api.answersJobs = false;
    await tester.runAsync(() async {
      Get.put(CalendarViewController(auth: auth));
      expect((await open(month)).data.value!.failed, isTrue);

      // Postings that are turned off are not missed.
      settings.calendarJobs.value = false;
      expect((await open(month)).data.value!.failed, isFalse);
    });
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  });

  test('events near midnight appear on their Seoul calendar day', () async {
    Get.put(CalendarViewController(auth: auth));
    api.events = () async => [
      Event.fromJson({
        'id': 3,
        'title': '자정 행사',
        'startAt': '2026-11-07T00:30:00+09:00',
        'endAt': '2026-11-07T12:00:00',
      }),
    ];

    final page = await open(month);

    expect(page.entriesOn(DateTime(2026, 11, 6)), isEmpty);
    final shown = page.entriesOn(DateTime(2026, 11, 7)).single;
    expect(shown.startDate.hour, 0);
    expect(shown.startDate.minute, 30);
    expect(shown.endDate.hour, 12);
    expect(page.entriesOn(DateTime(2026, 11, 8)), isEmpty);
  });

  test('a day with nothing on it points to the next day that has', () async {
    final calendar = Get.put(CalendarViewController(auth: auth));
    api.events = () async => [aOnly];

    final page = await open(month);

    expect(
      page.nextDayWithEntries(DateTime.utc(2026, 11, 1)),
      DateTime.utc(2026, 11, 9),
    );
    expect(page.nextDayWithEntries(DateTime.utc(2026, 11, 9)), isNull);
    // A section opened in full closes on another day.
    page.expanded.add(CalendarEntryType.jobDeadline.name);
    calendar.selectDay(DateTime(2026, 11, 10));
    expect(page.expanded, isEmpty);
  });

  test('entries keep their event, and show only the layers turned on', () {
    final calendar = Get.put(CalendarViewController(auth: auth));
    final event = Event(
      id: 5,
      title: '세미나',
      startAt: DateTime.utc(2026, 11, 9, 1),
      recruitmentEndAt: DateTime.utc(2026, 11, 5, 9),
    );
    // The app put the event on the device's calendar, as another event.
    device.registered['5'] = 'device-5';
    final data = CalendarMonthData(
      events: [event],
      jobs: [job],
      deviceEvents: [
        _deviceEvent('device-5', '세미나'),
        _deviceEvent('device-9', '치과'),
      ],
    );
    List<CalendarEntryType> types() => [
      for (final entry in calendar.entriesFor(data)) entry.type,
    ];

    expect(calendar.entriesFor(data).first.event, same(event));
    expect(types(), [
      CalendarEntryType.eventDays,
      CalendarEntryType.recruitmentEnd,
      CalendarEntryType.jobPosted,
      CalendarEntryType.jobDeadline,
      CalendarEntryType.device,
    ]);
    // Without the event's days, its copy is the one to show them.
    settings.calendarEventDays.value = false;
    expect(types(), [
      CalendarEntryType.recruitmentEnd,
      CalendarEntryType.jobPosted,
      CalendarEntryType.jobDeadline,
      CalendarEntryType.device,
      CalendarEntryType.device,
    ]);
    settings.calendarRecruitment.value = false;
    settings.calendarJobs.value = false;
    expect(types(), [CalendarEntryType.device, CalendarEntryType.device]);
  });

  test('a 1.6 device save is visible even without a matching event date', () {
    final calendar = Get.put(CalendarViewController(auth: auth));
    device.registered['42'] = 'device-42';
    final saved = _deviceEvent('device-42', '세미나');
    final event = Event(
      id: 42,
      title: '세미나',
      recruitmentEndAt: DateTime.utc(2026, 11, 8, 1),
    );
    Iterable<String?> deviceIds(Event value) => calendar
        .entriesFor(CalendarMonthData(events: [value], deviceEvents: [saved]))
        .map((entry) => entry.deviceEventId)
        .whereType<String>();

    // 1.6 could create a device event at bookmark time for a contest with
    // no period. It is also possible to edit a saved event on the device.
    expect(deviceIds(event), ['device-42@0']);
    final moved = event.copyWith(startAt: DateTime.utc(2026, 11, 10, 1));
    expect(deviceIds(moved), ['device-42@0']);
    final same = event.copyWith(startAt: DateTime.utc(2026, 11, 9, 1));
    expect(deviceIds(same), isEmpty);
    expect(deviceIds(same.copyWith(title: '다른 행사')), ['device-42@0']);
  });

  test(
    '1.6 device events show before a fresh server month is available',
    () async {
      // The 1.6 calendar cache did not record an account. It must never be
      // passed off as the signed-in account's current bookmarks.
      final box = LocalBox('calendarCache');
      await box.write('2026-11', [
        {
          'id': 42,
          'title': '이전 계정 행사',
          'startAt': '2026-11-09T10:00:00.000',
          'endAt': null,
          'recruitmentStartAt': null,
          'recruitmentEndAt': null,
          'uri': 'https://example.org/programs/123',
          'thumbnail': '',
          'eventType': 'SEMINAR',
          'isBookmarked': true,
          'host': {'id': 1, 'name': '주최 기관', 'thumbnail': ''},
        },
      ]);
      final calendar = Get.put(CalendarViewController(auth: auth));
      device
        ..granted = true
        ..events = [_deviceEvent('device-42', '내 일정')];
      final reply = Completer<List<Event>>();
      api.events = () => reply.future;
      final first = Completer<CalendarMonthData>();
      final loading = calendar.loadMonth(month).map((data) {
        if (!first.isCompleted) first.complete(data);
        return data;
      }).last;
      await _until(() => api.eventRequests.isNotEmpty);
      expect(first.isCompleted, isTrue);
      final preview = await first.future;
      expect(preview.events, isEmpty);
      expect(preview.deviceEvents.single.eventId, 'device-42');
      expect(box.hasData('2026-11'), isFalse);
      reply.complete([aOnly]);
      expect((await loading).events.single.id, aOnly.id);

      device.granted = false;
      final afterRevocation = await calendar.loadMonth(month).toList();
      expect(afterRevocation.expand((row) => row.deviceEvents), isEmpty);
    },
  );

  test('a calendar of the phone can be left out', () async {
    final calendar = Get.put(CalendarViewController(auth: auth));
    device
      ..granted = true
      ..events = [
        _deviceEvent('mine', '치과'),
        _deviceEvent('shared', '회식', calendarId: 'ward'),
      ];
    Future<List<String?>> titles() async => [
      for (final event in (await calendar.loadMonth(month).last).deviceEvents)
        event.title,
    ];
    expect(await titles(), ['치과', '회식']);
    settings.hiddenDeviceCalendars.value = ['ward', 'gone'];
    expect(await titles(), ['치과']);
    settings.hiddenDeviceCalendars.value = [];

    // One that is off in the phone's own calendar, unless it is wanted here.
    device.switchedOff = {'ward'};
    expect(await titles(), ['치과']);
    settings.shownDeviceCalendars.value = ['ward'];
    expect(await titles(), ['치과', '회식']);
    settings.shownDeviceCalendars.value = [];

    // Rather too much than nothing.
    device.switchedOff = null;
    expect(await titles(), ['치과', '회식']);
  });

  test(
    'contests without an event period are marked by their recruitment dates',
    () async {
      Get.put(CalendarViewController(auth: auth));
      api.events = () async => [
        Event.fromJson({
          'id': 1017,
          'title': '간호 공모전',
          'startAt': null,
          'endAt': null,
          'recruitmentStartAt': '2026-11-03T00:00:00',
          'recruitmentEndAt': '2026-11-05T23:59:00',
        }),
      ];

      final page = await open(month);
      List<CalendarEntryType> on(int day) => [
        for (final entry in page.entriesOn(DateTime(2026, 11, day))) entry.type,
      ];

      // Its dates read as when applications open and close, not event days.
      expect(on(2), isEmpty);
      expect(on(3), [CalendarEntryType.recruitmentStart]);
      expect(on(4), isEmpty);
      expect(on(5), [CalendarEntryType.recruitmentEnd]);
      expect(on(6), isEmpty);
    },
  );

  test(
    'only the cache owner sees their bookmarks, even before logout cleanup',
    () async {
      final box = LocalBox('calendarCache');
      await box.write('2026-11', [aOnly.toJson()]);
      var calendar = Get.put(CalendarViewController(auth: auth));
      api.events = () async => [aOnly];
      final initial = await calendar.loadMonth(month).toList();
      expect(initial.single.events.single.title, aOnly.title);
      expect(box.hasData('2026-11'), isFalse);

      // The next launch shows the stored month before the server answers.
      await Get.delete<CalendarViewController>();
      calendar = Get.put(CalendarViewController(auth: auth));
      final cached = await calendar.loadMonth(month).first;
      expect(cached.settled, isFalse);
      expect(cached.events.single.title, aOnly.title);

      auth.signInAs('B');
      api.events = () async => [];
      final next = await calendar.loadMonth(month).toList();
      expect(next.single.events, isEmpty);
    },
  );

  test(
    'the disk limit applies to old and newly loaded months together',
    () async {
      final box = LocalBox('calendarCache');
      for (var i = 0; i < 60; i++) {
        box.writeInMemory('v2:uid:B:events:${2000 + i}-1', [aOnly.toJson()]);
      }
      box.writeInMemory('v2:uid:A:jobs:2026-10', [
        {'id': 7, 'title': '한' * 50000},
      ]);
      box.writeInMemory('v2:uid:A:jobs:2026-9', [
        {'id': 7.1},
      ]);
      final calendar = Get.put(CalendarViewController(auth: auth));
      await calendar.loadMonth(month).drain<void>();
      expect(box.keys, hasLength(48));
      expect(box.hasData('v2:uid:A:jobs:2026-10'), isFalse);
      expect(box.hasData('v2:uid:A:jobs:2026-9'), isFalse);
      expect(box.hasData('v2:uid:B:events:2000-1'), isFalse);
      expect(box.hasData('v2:uid:B:events:2059-1'), isTrue);

      await Future.wait([
        calendar.loadMonth(DateTime(2026, 12)).drain<void>(),
        calendar.loadMonth(DateTime(2027, 1)).drain<void>(),
      ]);
      expect(box.keys, hasLength(48));
      expect(box.hasData('v2:uid:A:events:2027-1'), isTrue);
      expect(box.hasData('v2:uid:A:jobs:2026-12'), isTrue);
    },
  );

  test('a broken job layer does not hide the saved event layer', () async {
    final box = LocalBox('calendarCache');
    box.writeInMemory('v2:uid:A:events:2026-11', [aOnly.toJson()]);
    box.writeInMemory('v2:uid:A:jobs:2026-11', [
      {'id': 7, 'postedAt': 'new format'},
    ]);
    final calendar = Get.put(CalendarViewController(auth: auth));
    final cached = await calendar.loadMonth(month).first;
    expect(cached.settled, isFalse);
    expect(cached.events.single.id, aOnly.id);
    expect(cached.jobs, isEmpty);
  });

  test('an oversized response leaves its last good preview in place', () async {
    final box = LocalBox('calendarCache');
    const key = 'v2:uid:A:events:2026-11';
    box.writeInMemory(key, [aOnly.toJson()]);
    final oversized = aOnly.copyWith(title: '한' * 50000);
    api.events = () async => [oversized];
    api.jobs = () async => [job];
    final calendar = Get.put(CalendarViewController(auth: auth));

    final loaded = await calendar.loadMonth(month).last;
    expect(loaded.events.single.title, oversized.title);
    expect(box.read<List>(key), [aOnly.toJson()]);
    expect(box.read<List>('v2:uid:A:jobs:2026-11'), [job.toJson()]);
  });

  test(
    'a request from before logout cannot repopulate a cleared calendar',
    () async {
      final calendar = Get.put(CalendarViewController(auth: auth));
      final started = Completer<void>();
      final reply = Completer<List<Event>>();
      api.events = () {
        started.complete();
        return reply.future;
      };
      final loading = calendar.loadMonth(month).toList();
      await started.future;
      auth.signInAs(null);
      await calendar.clearCache();
      auth.signInAs('A');
      reply.complete([aOnly]);
      expect(await loading, isEmpty);
      expect(LocalBox('calendarCache').keys, isEmpty);
    },
  );

  test('a guest is shown every event and posting', () async {
    auth.signInAs(null);
    final calendar = Get.put(CalendarViewController(auth: auth));

    expect(calendar.showsBookmarksOnly, isFalse);
    await calendar.loadMonth(month).drain<void>();
    expect(api.requests, [
      ('events', 2026, 11, false),
      ('jobs', 2026, 11, false),
    ]);
  });

  test('a nurse without an account asks for everything first', () async {
    auth.signInAs(null);
    final box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    Get.put(DutyStore(box: box))
        .saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    final calendar = Get.put(CalendarViewController(auth: auth));

    expect(calendar.showsBookmarksOnly, isTrue);
    final loaded = await calendar.loadMonth(month).toList();
    expect(loaded.last.settled, isTrue);
    expect(loaded.last.failed, isFalse);
    expect(api.requests, isEmpty);

    final page = await open(month);
    calendar.toggleBookmarksOnly();
    expect(calendar.showsBookmarksOnly, isFalse);
    await _until(() => api.eventRequests.isNotEmpty);
    expect(api.eventRequests.last, ('events', 2026, 11, false));
    expect(page.entries, isEmpty);
  });

  group('under a roster', () {
    late CalendarViewController calendar;
    late DutyStore store;

    setUp(() async {
      final box = LocalBox.open(MemoryStorage());
      await box.initStorage;
      store = Get.put(DutyStore(box: box));
      calendar = Get.put(CalendarViewController(auth: auth));
      api
        ..events = (() async => [aOnly])
        ..jobs = (() async => [job]);
    });

    void become(DutyRole role) =>
        store.saveSettings(DutySpaceSettings(role: role));

    test('events and postings stay out until they are asked for', () async {
      become(DutyRole.nurse);
      final page = await open(month);
      expect(calendar.layers.any, isFalse);
      expect(page.entries, isEmpty);
      expect(api.requests, [('events', 2026, 11, true)]);

      // Bookmarks come first.
      calendar.toggleLayer(CalendarLayer.eventDays);
      await _until(() => page.entries.isNotEmpty);
      expect(page.entries.every((entry) => entry.event != null), isTrue);
      calendar.toggleLayer(CalendarLayer.jobs);
      await _until(() => page.entries.any((entry) => entry.job != null));
      expect(api.requests.last, ('jobs', 2026, 11, true));
    });

    test('what the other calendar shows is left as it is', () async {
      become(DutyRole.student);
      final page = await open(month);
      expect(page.entries, isNotEmpty);
      calendar.showEverything();

      become(DutyRole.nurse);
      await _until(() => page.entries.isEmpty);
      expect(calendar.showsBookmarksOnly, isTrue);
      calendar.toggleLayer(CalendarLayer.eventDays);

      become(DutyRole.student);
      expect(calendar.showsBookmarksOnly, isFalse);
      expect(CalendarLayer.values.every(calendar.layers.contains), isTrue);
      await _until(() => page.entries.any((entry) => entry.job != null));

      become(DutyRole.nurse);
      expect(CalendarLayer.values.where(calendar.layers.contains), [
        CalendarLayer.eventDays,
      ]);
    });

    test('a widget shows the event it opens the calendar for', () async {
      become(DutyRole.nurse);
      final page = await open(month);
      expect(page.entries, isEmpty);

      calendar.openFor(bookmarksOnly: true, day: DateTime.utc(2026, 11, 20));
      await _until(() => page.entries.any((entry) => entry.job != null));
      expect(page.entries.any((entry) => entry.event != null), isTrue);
      expect(calendar.ownLayers.any, isFalse);

      calendar.returnToOwnScope();
      await _until(() => page.entries.isEmpty);

      // What is on the screen stays when one part of it is taken off.
      calendar.openFor(bookmarksOnly: true);
      calendar.toggleLayer(CalendarLayer.jobs);
      calendar.returnToOwnScope();
      expect(CalendarLayer.values.where(calendar.layers.contains), [
        CalendarLayer.eventDays,
        CalendarLayer.recruitment,
      ]);
    });
  });

  test(
    'everything is kept in memory alone, not stored for the account',
    () async {
      final calendar = Get.put(CalendarViewController(auth: auth));
      settings.calendarBookmarkedOnly.value = false;
      api.events = () async => [aOnly];

      await calendar.loadMonth(month).drain<void>();
      final again = await calendar.loadMonth(month).first;

      expect(api.eventRequests.first, ('events', 2026, 11, false));
      expect(again.events.single.title, aOnly.title);
      expect(LocalBox('calendarCache').keys, isEmpty);
    },
  );

  test(
    'an open calendar clears the previous account while the new account loads',
    () async {
      Get.put(CalendarViewController(auth: auth));
      api.events = () async => [aOnly];
      api.jobs = () async => [job];
      final page = await open(month);
      expect(page.entries, isNotEmpty);
      expect(page.byDay.value, isNotEmpty);
      expect(page.chips, isNotEmpty);

      final started = Completer<void>();
      final reply = Completer<List<Event>>();
      api.events = () {
        started.complete();
        return reply.future;
      };
      auth.signInAs('B');
      await started.future;
      expect(page.data.value, isNull);
      expect(page.entries, isEmpty);
      expect(page.byDay.value, isEmpty);
      expect(page.chips, isEmpty);
      reply.complete([]);
    },
  );

  test('switching to everything empties the month and asks again', () async {
    final calendar = Get.put(CalendarViewController(auth: auth));
    api.events = () async => [aOnly];
    final page = await open(month);
    expect(page.entries, isNotEmpty);

    final started = Completer<void>();
    final reply = Completer<List<Event>>();
    api.events = () {
      started.complete();
      return reply.future;
    };
    calendar.toggleBookmarksOnly();
    await started.future;
    expect(calendar.showsBookmarksOnly, isFalse);
    expect(page.entries, isEmpty);
    expect(api.eventRequests.last, ('events', 2026, 11, false));

    reply.complete([aOnly]);
    await _until(() => page.entries.isNotEmpty);
  });

  test('a widget opens another scope without changing the setting', () async {
    final calendar = Get.put(CalendarViewController(auth: auth));
    final page = await open(month);
    expect(api.eventRequests.last, ('events', 2026, 11, true));

    calendar.openFor(bookmarksOnly: false, day: DateTime.utc(2026, 11, 20));
    await _until(() => api.eventRequests.last == ('events', 2026, 11, false));
    expect(calendar.showsBookmarksOnly, isFalse);
    expect(calendar.selectedDay, DateTime.utc(2026, 11, 20));
    expect(settings.calendarBookmarkedOnly.value, isTrue);
    expect(page.entries, isEmpty);

    calendar.returnToOwnScope();
    expect(calendar.showsBookmarksOnly, isTrue);
    await _until(() => api.eventRequests.last == ('events', 2026, 11, true));

    // Switching it by hand is the person's own choice again.
    calendar.openFor(bookmarksOnly: false);
    calendar.toggleBookmarksOnly();
    expect(calendar.showsBookmarksOnly, isTrue);
    calendar.toggleBookmarksOnly();
    calendar.returnToOwnScope();
    expect(calendar.showsBookmarksOnly, isFalse);
    expect(settings.calendarBookmarkedOnly.value, isFalse);
  });

  test('job postings are asked for only while they are shown', () async {
    Get.put(CalendarViewController(auth: auth));
    settings.calendarJobs.value = false;
    api.jobs = () async => [job];
    final page = await open(month);
    expect(api.requests, [('events', 2026, 11, true)]);
    expect(page.data.value!.jobs, isNull);

    settings.calendarJobs.value = true;
    await _until(() => page.entries.any((entry) => entry.job != null));
    expect(api.requests.last, ('jobs', 2026, 11, true));

    // Turned off again, they are hidden without asking.
    settings.calendarJobs.value = false;
    await pumpEventQueue();
    expect(page.entries.where((entry) => entry.job != null), isEmpty);
    expect(api.requests.where((request) => request.$1 == 'jobs'), hasLength(1));
  });

  test('an open calendar drops an event unbookmarked elsewhere', () async {
    Get.put(CalendarViewController(auth: auth));
    api.events = () async => [aOnly];
    final page = await open(month);
    expect(page.entries, isNotEmpty);

    api.events = () async => [];
    BookmarkSync.event(aOnly.id, false);
    // It leaves at once, before the server confirms it.
    await _until(() => page.entries.isEmpty);
    await _until(() => api.eventRequests.length == 2);
  });

  test('an open calendar drops a posting unbookmarked elsewhere', () async {
    Get.put(CalendarViewController(auth: auth));
    api.jobs = () async => [job];
    final page = await open(month);
    expect(page.entries.where((entry) => entry.job != null), hasLength(2));

    api.jobs = () async => [];
    BookmarkSync.job(job.id, false);
    await _until(() => page.entries.isEmpty);
  });

  test('the bookmarks of the months looked at are known together', () async {
    final calendar = Get.put(CalendarViewController(auth: auth));
    expect(calendar.bookmarksSeen.events, isEmpty);
    api
      ..events = (() async => [aOnly])
      ..jobs = (() async => [job]);
    await open(month);
    final later = aOnly.copyWith(id: 2);
    api
      ..events = (() async => [aOnly, later])
      ..jobs = (() async => []);
    await open(DateTime(2026, 12));
    // One that runs over both months is still one.
    expect(calendar.bookmarksSeen.events.map((it) => it.id), [1, 2]);
    expect(calendar.bookmarksSeen.jobs.map((it) => it.id), [7]);

    BookmarkSync.event(aOnly.id, false);
    expect(calendar.bookmarksSeen.events.map((it) => it.id), [2]);
    auth.signInAs('B');
    expect(calendar.bookmarksSeen.events, isEmpty);
    expect(calendar.bookmarksSeen.jobs, isEmpty);
  });

  test('of everything on the calendar only bookmarks are told', () async {
    settings.calendarBookmarkedOnly.value = false;
    final calendar = Get.put(CalendarViewController(auth: auth));
    api.events = () async => [
      aOnly,
      aOnly.copyWith(id: 2, isBookmarked: false),
    ];
    await open(month);
    expect(calendar.bookmarksSeen.events.map((it) => it.id), [1]);
  });

  test('a month shows the selected day, or else today or its first', () {
    final year = DateTime.now().year + 2;
    final calendar = Get.put(
      CalendarViewController(auth: auth, initialDate: DateTime(year, 1, 31)),
    );

    expect(calendar.selectedDayIn(DateTime(year)), DateTime.utc(year, 1, 31));
    expect(calendar.selectedDayIn(DateTime(year, 2)), DateTime.utc(year, 2));
    expect(calendar.isTodaySelected, isFalse);

    calendar.onPageChanged(CalendarViewController.initPage + 1);
    expect(calendar.currentDate, DateTime(year, 2));
    expect(calendar.selectedDay, DateTime.utc(year, 2));

    // A day of the month on screen stays selected as its page settles.
    calendar.selectDay(DateTime(year, 2, 14));
    calendar.onPageChanged(CalendarViewController.initPage + 1);
    expect(calendar.selectedDay, DateTime.utc(year, 2, 14));
  });

  test('a day shown before the pages are laid out is selected', () {
    final calendar = Get.put(CalendarViewController(auth: auth));
    final page = CustomCalendarController(month);
    expect(calendar.isTodaySelected, isTrue);

    // One of the days shown around the month turns to its own.
    page.selectDay(DateTime(2026, 12, 1));
    expect(calendar.selectedDay, DateTime.utc(2026, 12, 1));

    calendar.showToday();
    expect(calendar.isTodaySelected, isTrue);
  });
}
