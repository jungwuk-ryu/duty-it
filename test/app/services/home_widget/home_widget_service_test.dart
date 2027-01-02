import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_link.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule_store.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/app_directories.dart';
import '../../../helpers/fake_firebase_auth.dart';

const _channel = MethodChannel('test/widgets');

WidgetScheduleItem _job(int id, {DateTime? closes}) => WidgetScheduleItem(
  isEvent: false,
  id: id,
  title: '공고 $id',
  dates: [if (closes != null) WidgetDate(WidgetDateKind.closes, closes)],
);

class _FullBox extends Fake implements LocalBox {
  @override
  T? read<T>(String key) => null;

  @override
  Future<void> write(String key, dynamic value) async =>
      throw const FileSystemException('full');

  @override
  Future<void> remove(String key) async =>
      throw const FileSystemException('full');
}

class _Api extends ApiClient {
  @override
  void onInit() {}

  List<Event> active = const [];
  List<Event> finished = const [];
  List<JobPosting> jobs = const [];
  bool failsJobs = false;
  bool failsFinished = false;
  bool guestFallback = false;
  final requests = <String>[];

  @override
  Future<RequestResult<EventsResponse>> getEvents({
    String? cursor,
    bool finished = false,
    bool bookmarked = false,
    int size = 10,
    String field = 'CREATED_AT',
    EventTypeQuery types = EventTypeQuery.all,
    int? hostId,
    String? searchKeyword,
    bool withoutClosed = false,
    DateTime? eventDateFrom,
    DateTime? eventDateTo,
    DateTime? recruitmentDateFrom,
    DateTime? recruitmentDateTo,
  }) async {
    requests.add('events ${finished ? 'finished' : 'active'} $bookmarked');
    if (finished && failsFinished) return RequestFail(null);
    return RequestSuccess(
      EventsResponse(
        events: finished ? this.finished : active,
        pageInfo: const EventsPageInfo(
          hasNext: false,
          nextCursor: null,
          pageSize: 100,
        ),
      ),
      guestFallback: guestFallback,
    );
  }

  @override
  Future<RequestResult<JobPostingsResponse>> getJobPostings({
    String? cursor,
    required bool bookmarked,
    int size = 10,
    String field = 'CREATED_AT',
    required List<WorkRegion> workRegions,
    required List<JobEmploymentType> employmentTypes,
    String? searchKeyword,
    int? companyId,
    NearbyOrigin? origin,
    int? radiusKm,
  }) async {
    requests.add('jobs $field $bookmarked');
    if (failsJobs) return RequestFail(null);
    return RequestSuccess(
      JobPostingsResponse(
        jobs: jobs,
        pageInfo: const CursorPageInfo(
          hasNext: false,
          nextCursor: null,
          pageSize: 100,
        ),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> sent;
  late Map<String, Object?> replies;
  late LocalBox box;
  late FakeFirebaseAuth auth;
  late DateTime now;
  late List<WidgetLink> opened;
  late List<HomeWidgetOffer> offers;

  /// Analytics, as `name {parameters}`.
  late List<String> events;
  late Future<WidgetSchedule?> Function() load;
  late bool isScreenFree;
  late bool failsToSave;

  setUpAll(() => LocalBox.init('homeWidgetTest'));

  setUp(() async {
    Get.reset();
    box = LocalBox('homeWidgetTest');
    await box.erase();
    sent = [];
    replies = {'installed': <Object?>[]};
    auth = FakeFirebaseAuth()..signInAs('A');
    now = DateTime.parse('2026-12-16T10:00:00+09:00');
    opened = [];
    offers = [];
    events = [];
    isScreenFree = true;
    failsToSave = false;
    load = () async => WidgetSchedule.of([
      _job(1, closes: DateTime.utc(2026, 12, 18)),
      _job(2),
    ], now: now);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          sent.add(call);
          if (failsToSave && call.method == 'save') {
            throw PlatformException(code: 'storage');
          }
          return replies[call.method];
        });
  });

  tearDown(() async {
    Get.reset();
    await auth.changes.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  HomeWidgetService start({
    TargetPlatform platform = TargetPlatform.iOS,
    Directory? directory,
  }) => Get.put(
    HomeWidgetService(
      platform: HomeWidgetPlatform(
        channel: _channel,
        platform: platform,
        androidDirectory: directory == null ? null : () async => directory,
      ),
      auth: auth,
      box: box,
      loadSchedule: (_) => load(),
      open: opened.add,
      presentOffer: (offer) async => offers.add(offer),
      canPresent: () => isScreenFree,
      logEvent: (name, parameters) => events.add('$name $parameters'),
      now: () => now,
    ),
    permanent: true,
  );

  /// What is written to files takes longer on a busy machine, so what comes of
  /// it is waited for with [until].
  Future<void> settle({bool Function()? until}) async {
    for (
      var turn = 0;
      turn < 5 || turn < 500 && !(until?.call() ?? true);
      turn++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  List<Map<String, dynamic>> saved(String file) => [
    for (final call in sent)
      if (call.method == 'save' && call.arguments['file'] == file)
        jsonDecode(call.arguments['text'] as String) as Map<String, dynamic>,
  ];
  List<Object?> savedIds() => [
    for (final item in saved('schedule').last['items'] as List) item['id'],
  ];

  group('the schedule', () {
    test('is handed over once the main screen is up', () async {
      final service = start();
      await settle();
      expect(saved('schedule'), isEmpty);

      service.markNavigationReady();
      await settle();
      expect(savedIds(), [1, 2]);
      expect(saved('schedule').last['isSignedIn'], isTrue);
      expect(service.schedule.value?.items, hasLength(2));
    });

    test('is cleared as soon as the account signs out', () async {
      final service = start()..markNavigationReady();
      await settle();

      auth.signInAs(null);
      await settle();
      expect(saved('schedule').last, {
        'version': 1,
        'savedAt': '2026-12-16T01:00:00.000Z',
        'isSignedIn': false,
        'hasPast': false,
        'isCut': false,
        'items': <Object?>[],
      });
      expect(service.schedule.value?.isSignedIn, isFalse);
    });

    test('never keeps what loaded for an account that left', () async {
      final slow = Completer<WidgetSchedule?>();
      final service = start();
      await settle();
      load = () => slow.future;
      service.markNavigationReady();
      await settle();

      load = () async => WidgetSchedule.of([_job(9)], now: now);
      auth.signInAs('B');
      await settle();
      slow.complete(WidgetSchedule.of([_job(1)], now: now));
      await settle();
      expect(savedIds(), [9]);
      for (final schedule in saved('schedule')) {
        for (final item in schedule['items'] as List) {
          expect(item['id'], isNot(1));
        }
      }
    });

    test('of another account is taken back at the next start', () async {
      await box.write('scheduleOwner', 'Z');
      start();
      await settle();
      expect(saved('schedule').single['isSignedIn'], isFalse);
    });

    test('an interrupted ownership change is cleared even offline', () async {
      await box.write('scheduleOwner', '');
      await box.write('scheduleSavedAt', now.toIso8601String());
      load = () async => null;
      start().markNavigationReady();
      await settle();
      expect(saved('schedule').single['isSignedIn'], isFalse);
      expect(box.hasData('scheduleOwner'), isFalse);
    });

    test('does not publish without durable ownership but can clear', () async {
      final store = WidgetScheduleStore(
        platform: HomeWidgetPlatform(
          channel: _channel,
          platform: TargetPlatform.iOS,
        ),
        box: _FullBox(),
      );
      expect(await store.save((await load())!, owner: 'A'), isFalse);
      expect(saved('schedule'), isEmpty);
      await store.clear();
      expect(saved('schedule').single['isSignedIn'], isFalse);
    });

    test(
      'takes back a schedule if the user leaves during publication',
      () async {
        final save = Completer<void>();
        replies['save'] = save.future;
        final service = start();
        final refresh = service.refreshSchedule();
        await settle();
        expect(saved('schedule').single['isSignedIn'], isTrue);
        expect(box.read('scheduleOwner'), '');
        auth.signInAs(null);
        save.complete();
        expect(await refresh, isFalse);
        await settle();
        expect(saved('schedule').last['isSignedIn'], isFalse);
        expect(service.schedule.value, isNull);
        expect(box.hasData('scheduleOwner'), isFalse);
      },
    );

    test('that could not be taken back is, at the next start', () async {
      start().markNavigationReady();
      await settle();

      failsToSave = true;
      auth.signInAs(null);
      await settle();
      failsToSave = false;
      sent.clear();

      Get.reset();
      start();
      await settle();
      expect(saved('schedule').single['isSignedIn'], isFalse);
      expect(saved('schedule').single['items'], isEmpty);
    });

    test('stays as it was if it cannot be loaded', () async {
      load = () async => null;
      start().markNavigationReady();
      await settle();
      expect(saved('schedule'), isEmpty);
    });

    test('loads again on coming back only after a while', () async {
      final service = start()..markNavigationReady();
      await settle();
      expect(saved('schedule'), hasLength(1));

      now = now.add(const Duration(minutes: 9));
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(saved('schedule'), hasLength(1));

      now = now.add(const Duration(minutes: 2));
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(saved('schedule'), hasLength(2));
    });

    test('lets go at once of a bookmark taken off', () async {
      final service = start()..markNavigationReady();
      await settle();
      BookmarkSync.job(1, false);
      expect([for (final item in service.schedule.value!.items) item.id], [2]);
      service.onClose();
    });

    test('does not get it back from what was loading meanwhile', () async {
      final loaded = await load();
      final answer = Completer<WidgetSchedule?>();
      load = () => answer.future;
      final service = start()..markNavigationReady();
      await settle();
      BookmarkSync.job(1, false);
      answer.complete(loaded);
      await settle();
      expect([for (final item in service.schedule.value!.items) item.id], [2]);
      expect(savedIds(), [2]);
      service.onClose();
    });

    test('loads once for several bookmarks in a row', () async {
      start().markNavigationReady();
      await settle();
      HomeWidgetService.current!.onBookmarkChanged(isBookmarked: true);
      BookmarkSync.job(1, true, fromSiri: true);
      BookmarkSync.event(2, false);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await settle();
      expect(saved('schedule'), hasLength(2));
    });
  });

  test('settings carry the server and the last region, and no login', () async {
    dotenv.testLoad(fileInput: 'server=https://example.test');
    addTearDown(dotenv.clean);
    final service = start();
    await service.setHidesNames(true);
    expect(service.hidesNames.value, isTrue);
    expect(box.read<bool>('hideNames'), isTrue);
    expect(saved('settings').single['hidesNames'], isTrue);
    for (final settings in saved('settings')) {
      expect(settings.keys.toSet(), {
        'version',
        'server',
        'hidesNames',
        'jobRegions',
      });
    }
  });

  test(
    'unreadable widget values do not expose names or block logout',
    () async {
      dotenv.testLoad(fileInput: 'server=https://example.test');
      addTearDown(dotenv.clean);
      await box.write('hideNames', 'future-value');
      await box.write('scheduleOwner', <String>['unknown']);
      await box.write('installed', 3);
      await box.write('hadBookmarks:A', 'yes');
      final service = start()..markNavigationReady();
      await settle();
      expect(service.hidesNames.value, isTrue);
      expect(saved('settings').single['hidesNames'], isTrue);
      expect(box.read('hideNames'), 'future-value');
      expect(saved('schedule').first['isSignedIn'], isFalse);
      await service.clear().timeout(const Duration(seconds: 2));
      expect(saved('schedule').last['isSignedIn'], isFalse);
    },
  );

  test('a failed native settings write keeps the previous switch', () async {
    dotenv.testLoad(fileInput: 'server=https://example.test');
    addTearDown(dotenv.clean);
    await box.write('hideNames', true);
    final service = start();
    failsToSave = true;
    await service.setHidesNames(false);
    expect(service.hidesNames.value, isTrue);
    expect(box.read('hideNames'), isTrue);
  });

  group('a duty in the notification shade', () {
    late Directory directory;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('duit-widgets-');
      dotenv.testLoad(fileInput: 'server=https://example.test');
    });
    tearDown(() {
      dotenv.clean();
      directory.deleteSync(recursive: true);
    });

    HomeWidgetService phone() =>
        start(platform: TargetPlatform.android, directory: directory);
    // Null until it is written.
    Object? pins() {
      final file = File('${directory.path}/settings.json');
      if (!file.existsSync()) return null;
      return (jsonDecode(file.readAsStringSync()) as Map)['pinsDuty'];
    }

    int redraws() => sent
        .where(
          (call) =>
              call.method == 'reload' && call.arguments['file'] == 'settings',
        )
        .length;

    test('is there from when it is turned on, over a restart', () async {
      final service = phone()..markNavigationReady();
      await settle(until: () => redraws() > 0);
      expect(pins(), isFalse);

      expect(await service.setPinsDuty(true), isTrue);
      expect((service.pinsDuty.value, pins()), (true, true));
      // Another setting leaves it alone.
      await service.setHidesNames(true);
      expect((service.pinsDuty.value, pins()), (true, true));

      await Get.delete<HomeWidgetService>(force: true);
      sent.clear();
      final again = phone()..markNavigationReady();
      await settle(until: () => redraws() > 0);
      expect((again.pinsDuty.value, pins()), (true, true));
      expect(again.hidesNames.value, isTrue);

      expect(await again.setPinsDuty(false), isTrue);
      expect((again.pinsDuty.value, pins()), (false, false));
    });

    test('is shown again when the app comes back from the settings', () async {
      final service = phone()..markNavigationReady();
      await settle(until: () => redraws() > 0);
      sent.clear();
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(redraws(), 0);

      await service.setPinsDuty(true);
      sent.clear();
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle(until: () => redraws() > 0);
      expect(redraws(), 1);
    });

    test('stays off where the phone cannot keep it', () async {
      final service = phone();
      await settle();
      // Where the folder should be, there is a file.
      directory.deleteSync(recursive: true);
      File(directory.path).writeAsStringSync('');
      expect(await service.setPinsDuty(true), isFalse);
      expect(service.pinsDuty.value, isFalse);
      expect(box.read<Object?>('pinsDuty'), isNull);
    });

    test('is nothing an iPhone knows', () async {
      final service = start();
      await settle();
      expect(service.platform.hasNotices, isFalse);
      service.pinsDuty.value = true;
      expect(service.canPinDuty, isFalse);
    });

    test('may be kept out by the phone', () async {
      final platform = phone().platform;
      // A phone that does not say so lets it in.
      expect(await platform.isNoticeBlocked(), isFalse);
      replies['isNoticeBlocked'] = true;
      expect(await platform.isNoticeBlocked(), isTrue);
      await platform.openNoticeSettings();
      expect(sent.last.method, 'openNoticeSettings');
    });
  });

  test('incompatible native replies leave widget state alone', () async {
    final service = start();
    replies.addAll({'installed': true, 'canPin': 'yes'});
    await service.refreshInstalled();
    expect(service.installed.value, isNull);
    expect(
      await service.add(const HomeWidgetOffer(HomeWidgetKind.schedule)),
      isFalse,
    );
    expect(sent.where((call) => call.method == 'pin'), isEmpty);
  });

  test('tells which postings have been seen, unless some were left out', () {
    final service = start();
    service.jobsSeen(
      const JobFilter(
        workRegions: {WorkRegion.gyeonggi, WorkRegion.seoul},
        facilityTypes: {FacilityType.hospital},
      ),
      at: now,
    );
    service.jobsSeen(
      const JobFilter(employmentTypes: {JobEmploymentType.fullTime}),
      at: now,
    );
    service.jobsSeen(
      const JobFilter(careerFilters: {JobCareerFilter.entry}),
      at: now,
    );
    service.jobsSeen(const JobFilter(shifts: {ShiftTime.day}), at: now);
    final seen = sent.where((call) => call.method == 'jobsSeen');
    expect(seen.single.arguments, {
      'at': '2026-12-16T01:00:00.000Z',
      'regions': 'SEOUL,GYEONGGI',
      'facilities': 'HOSPITAL',
    });
  });

  test('opens the last link tapped once the main screen is up', () async {
    final service = start();
    expect(
      service.handleLink(Uri.parse('dutyit://jobs/1?from=new_jobs_medium')),
      isTrue,
    );
    expect(
      service.handleLink(
        Uri.parse('dutyit://calendar?bookmarks=1&from=schedule_small'),
      ),
      isTrue,
    );
    expect(opened, isEmpty);
    service.markNavigationReady();
    expect(opened.single, isA<WidgetCalendarLink>());
    expect(events, [
      'home_widget_open {from: new_jobs_medium}',
      'home_widget_open {from: schedule_small}',
    ]);

    // A shared event link is not the widget's to open.
    expect(service.handleLink(Uri.parse('dutyit://events/3')), isFalse);
    expect(
      service.handleLink(Uri.parse('https://www.dutyit.net/events/3')),
      isFalse,
    );
    expect(
      service.handleLink(Uri.parse('dutyit://events/3?from=schedule_lock')),
      isTrue,
    );
    expect(opened.last, isA<WidgetEventLink>());
  });

  group('offering the schedule widget', () {
    Future<HomeWidgetService> ready() async {
      final service = start()..markNavigationReady();
      await settle();
      return service;
    }

    Future<void> bookmark(
      HomeWidgetService service, {
      bool siri = false,
    }) async {
      service.onBookmarkChanged(isBookmarked: true, fromSiri: siri);
      await Future<void>.delayed(const Duration(milliseconds: 720));
      await settle();
    }

    test('comes once, after the second bookmark', () async {
      load = () async => WidgetSchedule.of([
        _job(1, closes: DateTime.utc(2026, 12, 18)),
      ], now: now);
      final service = await ready();
      await bookmark(service);
      expect(offers, isEmpty);

      load = () async => WidgetSchedule.of([
        _job(1, closes: DateTime.utc(2026, 12, 18)),
        _job(2, closes: DateTime.utc(2026, 12, 20)),
      ], now: now);
      await bookmark(service);
      expect(offers.single.kind, HomeWidgetKind.schedule);

      now = now.add(const Duration(days: 3));
      load = () async => WidgetSchedule.of([
        _job(1, closes: DateTime.utc(2026, 12, 28)),
        _job(2, closes: DateTime.utc(2026, 12, 30)),
      ], now: now);
      await bookmark(service);
      expect(offers, hasLength(1));
    });

    test('waits while the screen is taken or Siri made the bookmark', () async {
      final service = await ready();
      await bookmark(service, siri: true);
      expect(offers, isEmpty);
      isScreenFree = false;
      await bookmark(service);
      expect(offers, isEmpty);
      isScreenFree = true;
      await bookmark(service);
      expect(offers, hasLength(1));
    });

    test('does not come on a day with another introduction', () async {
      final service = await ready();
      await service.noteIntroduction();
      await bookmark(service);
      expect(offers, isEmpty);
    });

    test('does not come to someone who has it, or cannot', () async {
      replies['installed'] = [
        {'kind': 'schedule', 'size': 'small'},
      ];
      final service = await ready();
      await bookmark(service);
      expect(offers, isEmpty);
      expect(service.isInstalled(HomeWidgetKind.schedule), isTrue);

      // iOS 16 has no room for these widgets.
      replies['installed'] = null;
      service.installed.value = null;
      await bookmark(service);
      expect(offers, isEmpty);
      expect(service.isAvailable, isFalse);
    });

    test('someone with bookmarks from before gets a banner instead', () async {
      final service = await ready();
      expect(service.showsBanner.value, isTrue);
      await service.dismissBanner();
      expect(service.showsBanner.value, isFalse);

      now = now.add(const Duration(days: 1));
      await service.refreshSchedule();
      expect(service.showsBanner.value, isFalse);
      await bookmark(service);
      expect(offers, isEmpty);
    });

    test('someone new gets no banner', () async {
      final full = load;
      load = () async => WidgetSchedule.of(const [], now: now);
      final service = await ready();
      load = full;
      await service.refreshSchedule();
      expect(service.showsBanner.value, isFalse);
    });
  });

  test('offers the new-postings widget for a filter just set', () async {
    final service = start()..markNavigationReady();
    await settle();
    service.onJobFilterApplied(const JobFilter(showClosed: false));
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    expect(offers, isEmpty);

    service.onJobFilterApplied(
      const JobFilter(workRegions: {WorkRegion.busan}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    expect(offers.single.kind, HomeWidgetKind.newJobs);
    expect(offers.single.regions, {WorkRegion.busan});
    // Which the widget follows without a kind of employer of its own.
    expect(offers.single.facilities, {FacilityType.hospital});
  });

  test('offers it for the kinds of employers the filter names', () async {
    final service = start()..markNavigationReady();
    await settle();
    service.onJobFilterApplied(
      const JobFilter(facilityTypes: {FacilityType.careHospital}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    expect(offers.single.regions, isEmpty);
    expect(offers.single.facilities, {FacilityType.careHospital});
  });

  test('reports widgets added and removed, by kind and size alone', () async {
    replies['installed'] = [
      {'kind': 'schedule', 'size': 'small'},
      {'kind': 'new_jobs', 'size': 'medium'},
      {'kind': 'something_else', 'size': 'small'},
    ];
    final service = start()..markNavigationReady();
    await settle();
    expect(events, [
      'home_widget_added {widget: schedule_small}',
      'home_widget_added {widget: new_jobs_medium}',
    ]);

    events.clear();
    replies['installed'] = [
      {'kind': 'new_jobs', 'size': 'medium'},
    ];
    await service.refreshInstalled();
    expect(events, ['home_widget_removed {widget: schedule_small}']);
    events.clear();
    await service.refreshInstalled();
    expect(events, isEmpty);
  });

  test('asks the launcher to add a widget if it can', () async {
    final service = start(platform: TargetPlatform.android);
    const offer = HomeWidgetOffer(
      HomeWidgetKind.newJobs,
      regions: {WorkRegion.seoul},
      facilities: {FacilityType.hospital},
    );
    expect(await service.add(offer), isFalse);
    expect(sent.where((call) => call.method == 'pin'), isEmpty);

    replies.addAll({'canPin': true, 'pin': true});
    expect(await service.add(offer), isTrue);
    expect(sent.last.arguments, {
      'kind': 'new_jobs',
      'regions': 'SEOUL',
      'facilities': 'HOSPITAL',
    });
  });

  test('a phone that cannot open its box can still sign out', () async {
    // The box the other tests share is done writing.
    await settle();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async {
            mockAppDirectories();
            throw PlatformException(code: 'storage');
          },
        );
    final service = Get.put(
      HomeWidgetService(
        platform: HomeWidgetPlatform(
          channel: _channel,
          platform: TargetPlatform.iOS,
        ),
        auth: auth,
      ),
      permanent: true,
    );

    await service.clear().timeout(const Duration(seconds: 2));

    expect(service.hidesNames.value, isTrue);
    expect(saved('schedule').last['isSignedIn'], isFalse);
  });

  test('does nothing on other systems', () async {
    final service = start(platform: TargetPlatform.macOS)
      ..markNavigationReady()
      ..onBookmarkChanged(isBookmarked: true);
    await service.clear();
    await settle();
    expect(sent, isEmpty);
  });

  test('writes the files itself on Android, in one step', () async {
    final directory = Directory.systemTemp.createTempSync('duit-widgets-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final platform = HomeWidgetPlatform(
      channel: _channel,
      platform: TargetPlatform.android,
      androidDirectory: () async => Directory('${directory.path}/home_widget'),
    );
    await platform.saveSettings({'version': 1});
    await platform.saveSettings({'version': 2});
    final files = Directory('${directory.path}/home_widget')
        .listSync()
        .map((file) => file.uri.pathSegments.last);
    expect(files, ['settings.json']);
    expect(
      File('${directory.path}/home_widget/settings.json').readAsStringSync(),
      '{"version":2}',
    );
    expect(sent.last.method, 'reload');
  });

  test('says so if Android has no room for a file', () async {
    final directory = Directory.systemTemp.createTempSync('duit-widgets-');
    addTearDown(() => directory.deleteSync(recursive: true));
    // Where the folder should be, there is a file.
    File('${directory.path}/home_widget').writeAsStringSync('');
    final platform = HomeWidgetPlatform(
      channel: _channel,
      platform: TargetPlatform.android,
      androidDirectory: () async => Directory('${directory.path}/home_widget'),
    );
    expect(await platform.saveSettings({'version': 1}), isFalse);
    expect(sent, isEmpty);
  });

  test(
    'Android leaves active writes alone and reclaims abandoned ones',
    () async {
      final directory = Directory.systemTemp.createTempSync('duit-widgets-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final platform = HomeWidgetPlatform(
        channel: _channel,
        platform: TargetPlatform.android,
        androidDirectory: () async => directory,
      );
      final pending = File('${directory.path}/schedule.json.tmp')
        ..writeAsStringSync('pending');
      expect(await platform.saveSchedule({'version': 1}), isFalse);
      expect(pending.readAsStringSync(), 'pending');
      pending.setLastModifiedSync(
        DateTime.now().subtract(const Duration(hours: 1)),
      );
      expect(await platform.saveSchedule({'version': 2}), isTrue);
      expect(pending.existsSync(), isFalse);
    },
  );

  group('loading the bookmarks', () {
    late _Api api;
    late WidgetScheduleStore store;

    setUp(() {
      // Whether a posting is closed is told by its own clock.
      JobPostingX.clock = () => now;
      addTearDown(() => JobPostingX.clock = DateTime.now);
      api = _Api();
      store = WidgetScheduleStore(
        platform: HomeWidgetPlatform(
          channel: _channel,
          platform: TargetPlatform.iOS,
        ),
        box: box,
        now: () => now,
      );
    });

    test('joins events and open postings', () async {
      api.active = [
        Event(
          id: 5,
          title: '학술대회',
          startAt: DateTime.parse('2026-12-17T01:00:00Z'),
        ),
      ];
      api.jobs = [
        JobPosting(id: 6, title: '간호사', expiresAt: DateTime(2026, 12, 20)),
        JobPosting(id: 7, title: '마감된 공고', isActive: false),
      ];
      final schedule = await store.load(api);
      expect(schedule?.items.map((item) => item.id), [5, 6]);
      expect(schedule?.hasPast, isTrue);
      expect(api.requests, ['events active true', 'jobs EXPIRES_AT true']);
    });

    test('tells past bookmarks from none', () async {
      expect((await store.load(api))?.hasPast, isFalse);
      expect(api.requests.last, 'events finished true');
      api.finished = [Event(id: 5)];
      final schedule = await store.load(api);
      expect(schedule?.items, isEmpty);
      expect(schedule?.hasPast, isTrue);
    });

    test('gives up on failed or guest bookmark responses', () async {
      api.failsJobs = true;
      expect(await store.load(api), isNull);
      api.failsJobs = false;
      api.failsFinished = true;
      expect(await store.load(api), isNull);
      api.failsFinished = false;
      api.guestFallback = true;
      expect(await store.load(api), isNull);
    });

    test('refuses oversized pages or labels before caching', () async {
      api.active = List.generate(101, (index) => Event(id: index + 1));
      expect(await store.load(api), isNull);
      api.active = [];
      api.jobs = [JobPosting(id: 1, title: '가' * 1025)];
      expect(await store.load(api), isNull);
    });
  });
}
