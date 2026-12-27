// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/bookmark/views/bookmark_view.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class _Core extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async {
    final apps = await super.initializeCore();
    for (final app in apps) {
      app.pluginConstants = {
        'plugins.flutter.io/firebase_crashlytics': {
          'isCrashlyticsCollectionEnabled': false,
        },
      };
    }
    return apps;
  }
}

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  bool isLoggined() => true;
}

class _Filters extends SearchFilterService {
  @override
  // The fixture changes filters in memory without production storage.
  // ignore: must_call_super
  void onInit() {}
}

class _Jobs extends JobFilterService {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Bookmarks extends BookmarkViewController {
  @override
  // Fetch explicitly so tests control every pending page and response.
  // ignore: must_call_super
  void onInit() {}
}

class _Main extends GetxController implements MainViewController {
  @override
  void openEndDrawer() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api extends ApiClient {
  @override
  void onInit() {}
  final responses = <FutureOr<RequestResult<EventsResponse>>>[];
  final calls =
      <
        ({
          bool finished,
          bool bookmarked,
          String? cursor,
          int? host,
          String? search,
          EventTypeQuery types,
          bool withoutClosed,
          (DateTime?, DateTime?, DateTime?, DateTime?) dates,
        })
      >[];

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
    calls.add((
      finished: finished,
      bookmarked: bookmarked,
      cursor: cursor,
      host: hostId,
      search: searchKeyword,
      types: types,
      withoutClosed: withoutClosed,
      dates: (
        eventDateFrom,
        eventDateTo,
        recruitmentDateFrom,
        recruitmentDateTo,
      ),
    ));
    return await responses.removeAt(0);
  }
}

RequestSuccess<EventsResponse> _page(List<Event> events, {String? cursor}) =>
    RequestSuccess(
      EventsResponse(
        events: events,
        pageInfo: EventsPageInfo(
          hasNext: cursor != null,
          nextCursor: cursor,
          pageSize: events.length,
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const crashChannel =
      'dev.flutter.pigeon.firebase_crashlytics_platform_interface.FirebaseCrashlyticsHostApi.recordError';
  late _Api api;
  late _Filters filters;
  late BookmarkViewController controller;
  const active = Event(id: 1, title: '진행 중인 행사', isBookmarked: true);
  final ended = Event(
    id: 2,
    title: '종료된 북마크 행사',
    isBookmarked: true,
    endAt: DateTime.utc(2020),
  );

  setUpAll(() async {
    TestFirebaseCoreHostApi.setUp(_Core());
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          crashChannel,
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
  });
  tearDownAll(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(crashChannel, null),
  );
  setUp(() {
    Get.reset();
    Get.testMode = true;
    Get.put<AuthService>(_Auth());
    filters = Get.put<SearchFilterService>(_Filters()) as _Filters;
    api = Get.put<ApiClient>(_Api()) as _Api;
    controller = _Bookmarks();
    controller.selectedTab = BookmarkContentTab.event;
  });
  tearDown(() {
    Get.reset();
    if (!controller.isClosed) controller.onClose();
  });

  test(
    'only finished bookmarks are loaded in the first request cycle',
    () async {
      api.responses.addAll([
        _page([]),
        _page([ended], cursor: 'finished-next'),
        _page([ended.copyWith(id: 3)]),
      ]);
      await controller.fetchNextEventPage(clearPage: true);
      expect(api.calls.map((call) => call.finished), [false, true]);
      expect(
        controller.eventPagingState.items?.map((event) => event.value.id),
        [2],
      );
      expect(controller.eventPagingState.isLoading, isFalse);
      expect(controller.eventPagingState.hasNextPage, isTrue);
      await controller.fetchNextEventPage();
      expect(api.calls.last.finished, isTrue);
      expect(api.calls.last.cursor, 'finished-next');
      expect(
        controller.eventPagingState.items?.map((event) => event.value.id),
        [2, 3],
      );
      expect(controller.eventPagingState.hasNextPage, isFalse);
    },
  );

  test(
    'bookmarks without those that closed stop before the finished events',
    () async {
      filters.updateFilter(
        const SearchFilter(recruitment: RecruitmentFilter.withoutClosed),
      );
      api.responses.add(_page([active]));
      await controller.fetchNextEventPage(clearPage: true);
      expect(api.calls.single.withoutClosed, isTrue);
      expect(api.calls.single.bookmarked, isTrue);
      expect(controller.eventPagingState.hasNextPage, isFalse);
    },
  );

  test('finished-only bookmarked events retain both date ranges', () async {
    final dates = (
      DateTime(2026, 11, 1),
      DateTime(2026, 11, 30),
      DateTime(2026, 10, 1),
      DateTime(2026, 10, 31),
    );
    filters.updateFilter(
      SearchFilter(
        eventDateFrom: dates.$1,
        eventDateTo: dates.$2,
        recruitment: RecruitmentFilter.dateRange,
        recruitmentDateFrom: dates.$3,
        recruitmentDateTo: dates.$4,
      ),
    );
    api.responses.addAll([
      _page([]),
      _page([ended]),
    ]);
    await controller.fetchNextEventPage(clearPage: true);
    expect(api.calls.map((request) => request.dates), [dates, dates]);
    expect(api.calls.map((request) => request.finished), [false, true]);
    expect(controller.eventPagingState.items!.single.value.id, ended.id);
  });

  test(
    'a genuinely empty bookmark list checks both groups before finishing',
    () async {
      api.responses.addAll([_page([]), _page([])]);
      await controller.fetchNextEventPage(clearPage: true);
      expect(api.calls.map((call) => call.finished), [false, true]);
      expect(controller.eventPagingState.items, isEmpty);
      expect(controller.eventPagingState.hasNextPage, isFalse);
      expect(controller.eventPagingState.error, isNull);
    },
  );

  test(
    'explicitly excluding ended events does not request the finished group',
    () async {
      filters.updateFilter(const SearchFilter(showEnded: false));
      api.responses.add(_page([]));
      await controller.fetchNextEventPage(clearPage: true);
      expect(api.calls.map((call) => call.finished), [false]);
      expect(controller.eventPagingState.hasNextPage, isFalse);
    },
  );

  test(
    'active bookmarks retain precedence across active and finished pages',
    () async {
      api.responses.addAll([
        _page([active], cursor: 'active-next'),
        _page([active.copyWith(id: 4)]),
        _page([ended]),
      ]);
      await controller.fetchNextEventPage(clearPage: true);
      await controller.fetchNextEventPage();
      await controller.fetchNextEventPage();
      expect(api.calls.map((call) => call.finished), [false, false, true]);
      expect(api.calls.map((call) => call.cursor), [null, 'active-next', null]);
      expect(
        controller.eventPagingState.items?.map((event) => event.value.id),
        [1, 4, 2],
      );
    },
  );

  test('search and host/type filters are preserved when falling through to finished events', () async {
    filters.updateFilter(
      SearchFilter(
        typeCodes: {'SEMINAR'},
        host: const Host(id: 7, name: '주최'),
      ),
    );
    controller.searchQuery.value = '보수교육';
    api.responses.addAll([
      _page([]),
      _page([ended]),
    ]);
    await controller.fetchNextEventPage(clearPage: true);
    for (final call in api.calls) {
      expect(call.bookmarked, isTrue);
      expect(call.host, 7);
      expect(call.search, '보수교육');
      expect(call.types, const EventTypeQuery(['SEMINAR'], exact: false));
    }
  });

  test('refresh starts again with active events after previously loading finished events', () async {
    api.responses.addAll([
      _page([]),
      _page([ended]),
      _page([active]),
    ]);
    await controller.fetchNextEventPage(clearPage: true);
    await controller.fetchNextEventPage(clearPage: true);
    expect(api.calls.last.finished, isFalse);
    expect(controller.eventPagingState.items?.map((event) => event.value.id), [
      1,
    ]);
  });

  test(
    'failed finished fetch retains the active cursor for a safe retry',
    () async {
      api.responses.add(_page([active], cursor: 'active-next'));
      await controller.fetchNextEventPage(clearPage: true);
      final failed = Completer<RequestResult<EventsResponse>>();
      api.responses.addAll([_page([]), failed.future]);
      final loading = controller.fetchNextEventPage();
      await Future<void>.delayed(Duration.zero);
      failed.completeError(StateError('offline'));
      await loading;
      expect(controller.eventPagingState.error, isNotNull);
      expect(controller.eventPagingState.keys, ['active-next']);
      api.responses.addAll([
        _page([]),
        _page([ended]),
      ]);
      await controller.fetchNextEventPage();
      expect(api.calls[3].finished, isFalse);
      expect(api.calls[3].cursor, 'active-next');
      expect(api.calls[4].finished, isTrue);
      expect(api.calls[4].cursor, isNull);
      expect(
        controller.eventPagingState.items?.map((event) => event.value.id),
        [1, 2],
      );
      expect(controller.eventPagingState.error, isNull);
    },
  );

  testWidgets(
    'the bookmark page never shows an empty state while its finished bookmarks are pending',
    (tester) async {
      final finished = Completer<RequestResult<EventsResponse>>();
      api.responses.addAll([_page([]), finished.future]);
      Get.put<JobFilterService>(_Jobs());
      Get.put<MainViewController>(_Main());
      Get.put<BookmarkViewController>(controller);
      final loading = controller.fetchNextEventPage(clearPage: true);
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: BookmarkView()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(api.calls.map((call) => call.finished), [false, true]);
      expect(controller.eventPagingState.isLoading, isTrue);
      expect(find.textContaining('북마크된 행사가 없습니다.'), findsNothing);
      finished.complete(_page([ended]));
      await loading;
      await tester.pumpAndSettle();
      expect(find.text('종료된 북마크 행사'), findsOneWidget);
      expect(find.textContaining('북마크된 행사가 없습니다.'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
