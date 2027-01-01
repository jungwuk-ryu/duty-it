import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart' as device;
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/siri_bridge_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/fake_device_calendar.dart';

const _channel = MethodChannel('test/siri');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// What the app sent to the iOS side, which answers [replies].
  late List<MethodCall> sent;
  late Map<String, Object?> replies;
  late Completer<void> registrationsReceived;

  setUpAll(() async {
    await LocalBox.init(CalendarService.registeredEventsBoxName);
  });

  setUp(() async {
    Get.reset();
    await LocalBox(CalendarService.registeredEventsBoxName).erase();
    sent = [];
    replies = {};
    registrationsReceived = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          sent.add(call);
          if (call.method == 'forgetCalendarRegistrations') {
            registrationsReceived.complete();
          }
          return replies[call.method];
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    Get.reset();
  });

  List<String> sentMethods() => sent.map((call) => call.method).toList();

  test('opens what Siri asked for last, once the main screen is up', () async {
    final opened = <String>[];
    final service = SiriBridgeService(
      channel: _channel,
      enabled: true,
      openEvent: (id) async => opened.add('event $id'),
      openJobPosting: (id) async => opened.add('job $id'),
      openSection: (section) => opened.add('section $section'),
      openAssistant: () => opened.add('assistant'),
      search: (target, query) => opened.add('search $target $query'),
    );

    await service.handleCall(const MethodCall('openEvent', {'id': 12}));
    await service.handleCall(const MethodCall('openJobPosting', {'id': 34}));
    expect(opened, isEmpty);

    service.markNavigationReady();
    expect(opened, ['job 34']);

    await service.handleCall(
      const MethodCall('openSection', {'section': 'calendar'}),
    );
    await service.handleCall(
      const MethodCall('search', {'query': ' 보수교육 ', 'target': null}),
    );
    await service.handleCall(const MethodCall('search', {'query': '  '}));
    await service.handleCall(const MethodCall('openAssistant'));
    expect(opened, [
      'job 34',
      'section calendar',
      'search null 보수교육',
      'assistant',
    ]);
  });

  test('tells the iOS side it listens when it is registered', () async {
    Get.put(SiriBridgeService(channel: _channel, enabled: true));
    await pumpEventQueue();
    expect(sentMethods(), ['listen']);
  });

  test('does not use the channel off iOS', () async {
    final service = Get.put(SiriBridgeService(channel: _channel));
    service.showEvent(Event(id: 1).obs);
    service.reportBookmark('event', 1, true);
    service.markNavigationReady();
    await pumpEventQueue();
    expect(sent, isEmpty);
  });

  test(
    'a bookmark Siri changed reaches the lists and the page showing it',
    () async {
      final synced = <String>[];
      final service = SiriBridgeService(
        channel: _channel,
        enabled: true,
        syncEventBookmark: (id, value) => synced.add('event $id $value'),
        syncJobBookmark: (id, value) => synced.add('job $id $value'),
      );
      final shown = Event(id: 7).obs;
      final other = Event(id: 8).obs;
      service.showEvent(other);
      service.showEvent(shown);
      await pumpEventQueue();
      sent.clear();

      await service.handleCall(
        const MethodCall('bookmarkChanged', {
          'kind': 'event',
          'id': 7,
          'isBookmarked': true,
        }),
      );
      await service.handleCall(
        const MethodCall('bookmarkChanged', {
          'kind': 'job',
          'id': 9,
          'isBookmarked': false,
        }),
      );

      expect(synced, ['event 7 true', 'job 9 false']);
      expect(shown.value.isBookmarked, isTrue);
      expect(other.value.isBookmarked, isFalse);
      // The change came from Siri: nothing goes back to it.
      expect(sentMethods().where((m) => m == 'bookmarkChanged'), isEmpty);
    },
  );

  test('bookmarks changed in the app reach Siri, but not its own', () async {
    Get.put(SiriBridgeService(channel: _channel, enabled: true));
    await pumpEventQueue();
    sent.clear();

    BookmarkSync.event(5, true);
    BookmarkSync.job(6, false);
    BookmarkSync.event(7, true, fromSiri: true);
    await pumpEventQueue();

    expect(sent.map((call) => call.arguments), [
      {'kind': 'event', 'id': 5, 'isBookmarked': true},
      {'kind': 'job', 'id': 6, 'isBookmarked': false},
    ]);
  });

  test(
    'tells Siri the page on top, and the one under it once that closes',
    () async {
      final service = SiriBridgeService(channel: _channel, enabled: true);
      final eventRx = Event(id: 1, title: '학술대회').obs;
      final jobRx = JobPosting(
        id: 2,
        title: '간호사 채용',
        postingUrl: 'https://example.com/jobs/2',
      ).obs;

      final eventScreen = service.showEvent(eventRx);
      final jobScreen = service.showJobPosting(jobRx);
      // The posting under the page loads: only the page on top counts.
      eventRx.value = eventRx.value.copyWith(title: '2026 학술대회');
      await pumpEventQueue();
      service.hideScreen(jobScreen);
      // Closing it twice tells nothing more.
      service.hideScreen(jobScreen);
      await pumpEventQueue();
      service.hideScreen(eventScreen);
      await pumpEventQueue();

      expect(sentMethods(), [
        'setScreen',
        'setScreen',
        'setScreen',
        'clearScreen',
      ]);
      final calls = sent.map((call) => call.arguments as Map).toList();
      expect(calls[0]['title'], '학술대회');
      expect(calls[1]['kind'], 'job');
      expect(calls[1]['url'], 'https://example.com/jobs/2');
      expect(calls[2]['title'], '2026 학술대회');
      expect(calls[3], {'kind': 'event', 'id': 1});
      // Only opening a page counts as opening it.
      expect(calls.take(3).map((call) => call['opened']), [true, true, false]);
    },
  );

  test('takes in the events Siri saved to the calendar', () async {
    final plugin = FakeDeviceCalendar();
    final calendar = CalendarService(plugin: plugin);
    Future<void> saveInApp(String id) => calendar.addEvent(
      calendarId: 'personal',
      title: '앱에서 저장한 행사',
      startDate: DateTime.utc(2026, 12, 20, 5),
      endDate: DateTime.utc(2026, 12, 20, 6),
      id: id,
    );
    await saveInApp('40');
    await saveInApp('41');
    final appCopy = calendar.getRegisteredEventId('41');
    // The user removed the app's copy of 40 in their calendar app.
    plugin.events.remove(calendar.getRegisteredEventId('40'));
    final registrations = {'40': 'siri-40', '41': 'siri-41', '42': 'siri-42'};
    replies['calendarRegistrations'] = registrations;
    final service = SiriBridgeService(
      channel: _channel,
      enabled: true,
      calendarService: () => calendar,
    );

    // Not before the main screen: the calendar may not be ready yet.
    await service.handleCall(const MethodCall('calendarRegistrationsChanged'));
    expect(sentMethods(), isEmpty);

    service.markNavigationReady();
    // The acknowledgment waits for I/O, not just a few event-loop turns.
    await registrationsReceived.future.timeout(const Duration(seconds: 5));

    expect(sentMethods(), [
      'calendarRegistrations',
      'forgetCalendarRegistrations',
    ]);
    expect(sent.last.arguments, {'registrations': registrations});
    expect(calendar.getRegisteredEventId('40'), 'siri-40');
    expect(calendar.getRegisteredEventId('41'), appCopy);
    expect(calendar.getRegisteredEventId('42'), 'siri-42');
    expect(calendar.revision.value, 3);
  });

  test('leaves Siri its calendar events until the calendar is up', () async {
    replies['calendarRegistrations'] = {'42': 'siri-42'};
    final service = SiriBridgeService(
      channel: _channel,
      enabled: true,
      calendarService: () => null,
    )..markNavigationReady();
    await pumpEventQueue();
    await service.syncCalendarRegistrations();
    expect(sent, isEmpty);
  });

  test('leaves Siri its calendar events when taking them in fails', () async {
    final plugin = _UnreadableCalendar();
    final calendar = CalendarService(plugin: plugin);
    await calendar.addEvent(
      calendarId: 'personal',
      title: '앱에서 저장한 행사',
      startDate: DateTime.utc(2026, 12, 20, 5),
      endDate: DateTime.utc(2026, 12, 20, 6),
      id: '41',
    );
    plugin.failReads = true;
    replies['calendarRegistrations'] = {'41': 'siri-41'};
    SiriBridgeService(
      channel: _channel,
      enabled: true,
      calendarService: () => calendar,
    ).markNavigationReady();
    await pumpEventQueue();

    // No word back to Siri, which keeps it for the next try.
    expect(sentMethods(), ['calendarRegistrations']);
    expect(calendar.getRegisteredEventId('41'), isNot('siri-41'));
  });

  test(
    'restores Siri handling after an auth reset force-deletes services',
    () async {
      final original = SiriBridgeService.ensureRegistered();
      expect(SiriBridgeService.current, same(original));
      await Get.deleteAll(force: true);
      expect(SiriBridgeService.current, isNull);
      final restored = SiriBridgeService.ensureRegistered();
      expect(restored, isNot(same(original)));
      expect(SiriBridgeService.current, same(restored));
    },
  );

  test('records match the server shape the iOS side reads', () {
    final event = Event(
      id: 3,
      title: '세미나',
      startAt: DateTime.parse('2026-12-20T14:00:00+09:00'),
      host: const Host(id: 9, name: '대한간호협회'),
    );
    final record = siriEventRecord(event);
    expect(record['startAt'], '2026-12-20T05:00:00.000Z');
    expect(record['endAt'], isNull);
    expect(record['eventTypeCode'], 'ETC');
    expect(record['eventTypeName'], '기타');
    expect(record.containsKey('eventType'), isFalse);
    expect(record['host'], {'name': '대한간호협회'});

    // A type the server added: Siri's fixed list sees the built-in type the
    // server shows older app versions for it.
    final internship = siriEventRecord(
      Event.fromJson({
        'id': 5,
        'eventType': 'TRAINING',
        'eventTypeCode': 'INTERNSHIP',
        'eventTypeName': '인턴십·수련',
      }),
    );
    expect(internship['eventTypeCode'], 'INTERNSHIP');
    expect(internship['eventType'], 'TRAINING');
    expect(internship['eventTypeName'], '인턴십·수련');

    final job = JobPosting(
      id: 4,
      title: '병동 간호사',
      closeType: JobCloseType.onHire,
      expiresAt: DateTime(2026, 12, 31, 23, 59),
    );
    final jobRecord = siriJobPostingRecord(job);
    expect(jobRecord['closeType'], 'ON_HIRE');
    // Korean wall time without an offset, as the API sends it.
    expect(jobRecord['expiresAt'], '2026-12-31T23:59:00.000');
    expect(siriJobPostingRecord(JobPosting(id: 5))['closeType'], isNull);
  });

  test('answers an unknown call as not implemented', () async {
    final service = SiriBridgeService(channel: _channel, enabled: true);
    await expectLater(
      service.handleCall(const MethodCall('unknown')),
      throwsA(isA<MissingPluginException>()),
    );
  });
}

/// A calendar that cannot be read, as when the plugin fails.
class _UnreadableCalendar extends FakeDeviceCalendar {
  bool failReads = false;

  @override
  Future<device.Event?> getEvent(String id) async {
    if (failReads) throw StateError('read failed');
    return super.getEvent(id);
  }
}
