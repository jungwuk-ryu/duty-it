import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/bookmark/bookmark_verification.dart';
import 'package:duty_it/app/modules/home/cache/home_view_cache.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/home_header.dart';
import 'package:duty_it/app/modules/event/widgets/event_host_card.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Analytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

class _FirebaseAuth extends Fake implements FirebaseAuth {
  @override
  User? currentUser;
}

class _FirebaseUser extends Fake implements User {
  _FirebaseUser(this.uid);
  @override
  final String uid;
}

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => true;
}

class _BookmarkReceiver extends HomeViewController {
  _BookmarkReceiver() : super(analytics: _Analytics());
  final updates = <bool>[];

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  void applyEventBookmark(int eventId, bool isBookmarked) {
    updates.add(isBookmarked);
  }
}

class _SlowCache extends Fake implements HomeViewCache {
  final flush = Completer<void>();

  @override
  Future<void> saveEvents(String? uid, EventsResponse response) => flush.future;
}

class _Api extends ApiClient {
  final requests =
      <
        ({
          int? hostId,
          String? search,
          bool bookmarked,
          bool finished,
          EventTypeQuery types,
          String? cursor,
          bool withoutClosed,
          (DateTime?, DateTime?, DateTime?, DateTime?) dates,
        })
      >[];
  final responses = <Completer<RequestResult<EventsResponse>>>[];
  final bookmark = Completer<RequestResult<bool>>();
  final toggled = <int>[];

  @override
  Future<RequestResult<bool>> toggleBookmark(int eventId) {
    toggled.add(eventId);
    return bookmark.future;
  }

  @override
  // ignore: must_call_super
  void onInit() {}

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
  }) {
    requests.add((
      hostId: hostId,
      search: searchKeyword,
      bookmarked: bookmarked,
      finished: finished,
      types: types,
      cursor: cursor,
      withoutClosed: withoutClosed,
      dates: (
        eventDateFrom,
        eventDateTo,
        recruitmentDateFrom,
        recruitmentDateTo,
      ),
    ));
    final response = Completer<RequestResult<EventsResponse>>();
    responses.add(response);
    return response.future;
  }

  @override
  Future<RequestResult<List<AppNotification>>> getNotificationList(
    int page, {
    int size = 10,
  }) async => RequestSuccess([]);

  void complete(int index, List<Event> events, {String? next}) {
    responses[index].complete(
      RequestSuccess(
        EventsResponse(
          events: events,
          pageInfo: EventsPageInfo(
            hasNext: next != null,
            nextCursor: next,
            pageSize: 5,
          ),
        ),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late HomeViewController controller;
  late _FirebaseAuth firebaseAuth;
  late _Api api;
  late SearchFilterService filters;

  setUpAll(() async {
    await LocalBox.init(SearchFilterService.storageBoxName);
    await LocalBox.init(HomeViewCache.boxName);
  });

  setUp(() async {
    await LocalBox(SearchFilterService.storageBoxName).erase();
    await LocalBox(HomeViewCache.boxName).erase();
    Get.put<AuthService>(_Auth());
    filters = Get.put(SearchFilterService());
    api = _Api();
    Get.put<ApiClient>(api);
    firebaseAuth = _FirebaseAuth();
    controller = HomeViewController(
      analytics: _Analytics(),
      auth: firebaseAuth,
    );
    controller.loadEventListFromCache = false;
  });

  tearDown(() async {
    controller.onClose();
    Get.reset();
  });

  const host = Host(id: 60, name: '한국재활간호학회');

  // Every event type but volunteering, which has its own list.
  final feedTypes = EventTypeQuery([
    for (final type in EventType.values)
      if (type != EventType.VOLUNTEER) type.name,
  ], exact: false);

  test('the events list leaves volunteering out, picked or not', () async {
    final first = controller.fetchNextPage(clearPage: true);
    await pumpEventQueue();
    expect(api.requests.single.types, feedTypes);
    expect(api.requests.single.types.codes, isNot(contains('VOLUNTEER')));
    api.complete(0, [const Event(id: 1)]);
    await first;

    filters.updateFilter(
      const SearchFilter(typeCodes: {'VOLUNTEER', 'SEMINAR'}),
    );
    final before = api.requests.length;
    final second = controller.fetchNextPage(clearPage: true);
    await pumpEventQueue();
    expect(
      api.requests.last.types,
      const EventTypeQuery(['SEMINAR'], exact: false),
    );
    api.complete(before, [const Event(id: 2)]);
    await second;
  });

  test(
    'a past date range finds finished-only events in the first loading cycle',
    () async {
      final from = DateTime(2026, 10, 1);
      filters.updateFilter(SearchFilter(eventDateFrom: from));
      final load = controller.fetchNextPage(clearPage: true);
      await pumpEventQueue();
      api.complete(0, []);
      await pumpEventQueue();
      expect(api.requests, hasLength(2));
      expect(api.requests.last.finished, isTrue);
      expect(api.requests.last.dates.$1, from);
      expect(controller.pagingState.isLoading, isTrue);
      api.complete(1, [const Event(id: 3)]);
      await load;
      expect(controller.pagingState.pages!.single.single.eventRx.value.id, 3);
      expect(controller.pagingState.hasNextPage, isFalse);
    },
  );

  test(
    'date filters survive the transition from active to finished event pages',
    () async {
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
      final first = controller.fetchNextPage(clearPage: true);
      await pumpEventQueue();
      api.complete(0, [const Event(id: 1)]);
      await first;
      final next = controller.fetchNextPage();
      await pumpEventQueue();
      api.complete(1, [const Event(id: 2)]);
      await next;
      expect(api.requests.map((request) => request.dates), [dates, dates]);
      expect(api.requests.map((request) => request.finished), [false, true]);
    },
  );

  test('a list that a refresh shows to have ended takes no more', () async {
    filters.updateFilter(const SearchFilter(showEnded: false));
    final first = controller.fetchNextPage(clearPage: true);
    await pumpEventQueue();
    api.complete(0, [const Event(id: 1), const Event(id: 2)], next: 'next');
    await first;

    // Scrolled to the end while the list, still shown, is fetched again.
    final refresh = controller.onPullToRefresh();
    final more = controller.fetchNextPage();
    await pumpEventQueue();
    api.complete(1, [const Event(id: 1)]);
    await refresh;
    await pumpEventQueue();
    expect(api.requests, hasLength(2));
    await more;
    expect(controller.pagingState.pages!.single.single.eventRx.value.id, 1);
  });

  test('a stalled disk flush does not block the next page', () async {
    final cache = _SlowCache();
    final home = HomeViewController(
      auth: firebaseAuth,
      analytics: _Analytics(),
      cache: cache,
    )..loadEventListFromCache = false;
    try {
      final first = home.fetchNextPage(clearPage: true);
      await pumpEventQueue();
      api.complete(0, [const Event(id: 1)], next: 'next');
      await pumpEventQueue();
      expect(home.pagingState.isLoading, isFalse);
      final next = home.fetchNextPage();
      await pumpEventQueue();
      expect(api.requests.last.cursor, 'next');
      api.complete(1, [const Event(id: 2)]);
      await Future.wait([first, next]);
    } finally {
      cache.flush.complete();
      home.onClose();
    }
  });

  test('a cyclic cursor fails without appending duplicate pages', () async {
    Future<void> fetch(int id, String cursor) async {
      final load = controller.fetchNextPage(clearPage: api.requests.isEmpty);
      await pumpEventQueue();
      api.complete(api.responses.length - 1, [Event(id: id)], next: cursor);
      await load;
    }

    await fetch(1, 'a');
    await fetch(2, 'b');
    await fetch(1, 'a');
    expect(controller.pagingState.keys, ['a', 'b']);
    expect(controller.pagingState.error, isNotNull);
    expect(controller.pagingState.isLoading, isFalse);

    await fetch(3, 'c');
    expect(api.requests.last.cursor, 'b');
    expect(controller.pagingState.keys, ['a', 'b', 'c']);
    expect(controller.pagingState.error, isNull);
  });

  test('a missing next cursor leaves the last good page intact', () async {
    final first = controller.fetchNextPage(clearPage: true);
    await pumpEventQueue();
    api.complete(0, [const Event(id: 1)]);
    await first;

    final refresh = controller.onPullToRefresh();
    await pumpEventQueue();
    api.responses.last.complete(
      RequestSuccess(
        const EventsResponse(
          events: [Event(id: 2)],
          pageInfo: EventsPageInfo(
            hasNext: true,
            nextCursor: null,
            pageSize: 5,
          ),
        ),
      ),
    );
    await refresh;
    expect(controller.pagingState.pages!.single.single.event.id, 1);
    expect(HomeViewCache().getEvents(null)!.events.single.id, 1);
  });

  test('a public fallback never clears a signed-in bookmark', () async {
    firebaseAuth.currentUser = _FirebaseUser('A');
    final first = controller.fetchNextPage(clearPage: true);
    await pumpEventQueue();
    api.complete(0, [const Event(id: 1, isBookmarked: true)]);
    await first;

    final refresh = controller.onPullToRefresh();
    await pumpEventQueue();
    api.responses.last.complete(
      RequestSuccess(
        const EventsResponse(
          events: [Event(id: 1), Event(id: 2)],
          pageInfo: EventsPageInfo(
            hasNext: false,
            nextCursor: null,
            pageSize: 5,
          ),
        ),
        guestFallback: true,
      ),
    );
    await refresh;
    final cards = controller.pagingState.pages!.single;
    expect(cards.first.event.isBookmarked, isTrue);
    expect(cards.last.event.id, 2);
    expect(cards.every((card) => card.eventRx.needsBookmarkRefresh), isTrue);
    expect(HomeViewCache().getEvents('A')!.events.single.isBookmarked, isTrue);
  });

  test('the preview cannot toggle a save or mask a real page', () async {
    firebaseAuth.currentUser = _FirebaseUser('A');
    final cache = HomeViewCache();
    await cache.saveEvents(
      'A',
      const EventsResponse(
        events: [Event(id: 7, title: '업데이트 전')],
        pageInfo: EventsPageInfo(hasNext: true, nextCursor: 'old', pageSize: 5),
      ),
    );
    controller.loadEventListFromCache = true;
    final fetch = controller.fetchNextPage(clearPage: true);
    await pumpEventQueue();
    final preview = controller.pagingState.pages!.single.single;
    expect(preview.event.title, '업데이트 전');
    api.bookmark.complete(RequestSuccess(false));
    await controller.onBookmarkButtonClick(preview.eventRx);
    expect(api.toggled, isEmpty);
    expect(api.requests.single.cursor, isNull);
    api.complete(0, [
      const Event(id: 7, title: '새 행사', isBookmarked: true),
    ], next: 'current');
    await fetch;
    final live = controller.pagingState.pages!.single.single;
    expect(live.event.title, '새 행사');
    expect(live.event.isBookmarked, isTrue);
    expect(controller.pagingState.keys, ['current']);
    await controller.onBookmarkButtonClick(live.eventRx);
    expect(api.toggled, [7]);
    expect(live.event.isBookmarked, isFalse);
  });

  for (final switchAccount in [false, true]) {
    test(
      'does not publish a ${switchAccount ? "stale" : "failed"} toggle',
      () async {
        final receiver = _BookmarkReceiver();
        Get.put<HomeViewController>(receiver);
        firebaseAuth.currentUser = _FirebaseUser('A');
        final event = const Event(id: 1, isBookmarked: true).obs;
        final pending = controller.onBookmarkButtonClick(event);
        expect(event.value.isBookmarked, isFalse);
        if (switchAccount) {
          firebaseAuth.currentUser = _FirebaseUser('B');
          api.bookmark.complete(RequestSuccess(false));
        } else {
          api.bookmark.complete(RequestFail(null));
        }
        await pending;
        expect(event.value.isBookmarked, isTrue);
        expect(receiver.updates, isEmpty);
      },
    );
  }

  test(
    'clearing a pending search never promotes it to the home cache',
    () async {
      final first = controller.fetchNextPage(clearPage: true);
      await pumpEventQueue();
      api.complete(0, [const Event(id: 1)]);
      await first;

      controller.searchQuery.value = 'query';
      controller.loadEventListFromCache = true;
      final search = controller.fetchNextPage(clearPage: true);
      await pumpEventQueue();
      expect(controller.pagingState.pages, isNull);
      controller.searchQuery.value = '';
      api.complete(1, [const Event(id: 2)]);
      await search;
      expect(HomeViewCache().getEvents(null)!.events.single.id, 1);
    },
  );

  test(
    'a refresh that fails leaves the ended events where they were',
    () async {
      final first = controller.fetchNextPage(clearPage: true);
      await pumpEventQueue();
      api.complete(0, [const Event(id: 1)]);
      await first;
      final ended = controller.fetchNextPage();
      await pumpEventQueue();
      api.complete(1, [const Event(id: 2)], next: 'ended-2');
      await ended;

      // The snackbar that says so in debug builds needs an app; none runs.
      await runZonedGuarded(() async {
        final refresh = controller.onPullToRefresh();
        await pumpEventQueue();
        api.responses.last.complete(RequestFail(null));
        await refresh;
      }, (_, _) {});

      unawaited(controller.fetchNextPage());
      await pumpEventQueue();
      expect(api.requests.last.cursor, 'ended-2');
      expect(api.requests.last.finished, isTrue);
    },
  );

  test('a page asked for before a bookmark was set still has it', () async {
    final load = controller.fetchNextPage(clearPage: true);
    await pumpEventQueue();
    // On a page of its own, such as the event's details.
    controller.applyEventBookmark(2, true);
    api.complete(0, [const Event(id: 1), const Event(id: 2)]);
    await load;
    expect(
      [
        for (final card in controller.pagingState.pages!.single)
          card.eventRx.value.isBookmarked,
      ],
      [false, true],
    );
  });

  test('the next launch starts with the bookmarks as they are now', () async {
    final load = controller.fetchNextPage(clearPage: true);
    await pumpEventQueue();
    api.complete(0, [
      const Event(id: 1),
      const Event(id: 2, isBookmarked: true),
      const Event(id: 3, isBookmarked: true),
    ]);
    await load;
    controller
      ..applyEventBookmark(1, true)
      ..applyEventBookmark(2, false);
    await pumpEventQueue();
    expect(
      [
        for (final event in HomeViewCache().getEvents(null)!.events)
          event.isBookmarked,
      ],
      [true, false, true],
    );
  });

  test('events without those that closed neither go on to the finished ones nor reuse the general cached page', () async {
    await HomeViewCache().saveEvents(
      null,
      const EventsResponse(
        events: [Event(id: 99)],
        pageInfo: EventsPageInfo(hasNext: false, nextCursor: null, pageSize: 1),
      ),
    );
    controller.loadEventListFromCache = true;
    filters.updateFilter(
      const SearchFilter(recruitment: RecruitmentFilter.withoutClosed),
    );
    final load = controller.fetchNextPage(clearPage: true);
    await pumpEventQueue();
    expect(controller.pagingState.pages, isNull);
    expect(api.requests.single.withoutClosed, isTrue);
    expect(api.requests.single.finished, isFalse);
    api.complete(0, [const Event(id: 1)]);
    await load;
    expect(controller.pagingState.hasNextPage, isFalse);
    expect(HomeViewCache().getEvents(null)?.events.single.id, 99);
  });

  test('opens all events from the host without previous search or bookmark filters', () async {
    filters.updateFilter(
      const SearchFilter(
        typeCodes: {'SEMINAR'},
        host: Host(id: 134),
        showEnded: false,
      ),
    );
    controller.selectedTab = HomeTab.bookmark;
    controller.searchTextEditingController.text = '이전 검색어';
    controller.searchQuery.value = '이전 검색어';
    controller.onlyFinishedMode = true;

    controller.showHostEvents(host);
    await pumpEventQueue();

    expect(controller.selectedTab, HomeTab.event);
    expect(controller.searchTextEditingController.text, isEmpty);
    expect(filters.filter.host, host);
    expect(filters.filter.showEnded, isTrue);
    expect(api.requests.single.hostId, host.id);
    expect(api.requests.single.search, isNull);
    expect(api.requests.single.types, feedTypes);
    expect(api.requests.single.bookmarked, isFalse);
    expect(api.requests.single.finished, isFalse);
    expect(api.requests.single.cursor, isNull);

    api.complete(0, [const Event(id: 789, host: host)]);
    await pumpEventQueue();
    final finishedPage = controller.fetchNextPage();
    await pumpEventQueue();
    expect(api.requests.last.hostId, host.id);
    expect(api.requests.last.finished, isTrue);
    api.complete(1, [const Event(id: 640, host: host)]);
    await finishedPage;
    await pumpEventQueue();
  });

  test(
    'discards a pending unfiltered response after selecting a host',
    () async {
      final pending = controller.fetchNextPage(clearPage: true);
      await pumpEventQueue();
      expect(api.requests.single.hostId, isNull);

      controller.showHostEvents(host);
      api.complete(0, [const Event(id: 790, host: Host(id: 134))]);
      await pending;
      await pumpEventQueue();

      expect(api.requests.last.hostId, host.id);
      expect(controller.pagingState.pages, isNull);
      expect(controller.pagingState.isLoading, isTrue);

      api.complete(1, [const Event(id: 789, host: host)]);
      await pumpEventQueue();
      expect(
        controller.pagingState.pages!.single.single.eventRx.value.host,
        host,
      );
      expect(controller.pagingState.isLoading, isFalse);
    },
  );

  test(
    'guest and next account never render a previous owner’s cached bookmarks',
    () async {
      final owner = _FirebaseUser('owner-A');
      final cache = HomeViewCache();
      const privatePage = EventsResponse(
        events: [Event(id: 42, isBookmarked: true)],
        pageInfo: EventsPageInfo(hasNext: false, nextCursor: null, pageSize: 5),
        reqUrl: 'https://example.test/api/v2/events?hostId=7',
      );
      await cache.saveEvents(owner.uid, privatePage);
      expect(cache.getEvents(owner.uid)?.events.single.isBookmarked, isTrue);
      for (final user in [null, _FirebaseUser('owner-B')]) {
        firebaseAuth.currentUser = user;
        controller.loadEventListFromCache = true;
        final load = controller.fetchNextPage(clearPage: true);
        await pumpEventQueue();
        expect(controller.pagingState.pages, isNull);
        expect(cache.getEventsPath(user?.uid), isNull);
        // Change account while the request is still pending.
        firebaseAuth.currentUser = owner;
        api.complete(api.responses.length - 1, [
          const Event(id: 33, isBookmarked: true),
        ]);
        await load;
        expect(controller.pagingState.pages, isNull);
        expect(cache.getEvents(user?.uid), isNull);
      }
      expect(cache.getEvents(owner.uid)?.events.single.id, 42);
    },
  );

  test('background refresh replays only the current owner’s query and drops stale results', () async {
    final storage = LocalBox(HomeViewCache.boxName);
    final cache = HomeViewCache();
    const page = EventsResponse(
      events: [Event(id: 7, isBookmarked: true)],
      pageInfo: EventsPageInfo(hasNext: false, nextCursor: null, pageSize: 5),
      reqUrl: 'https://example.test/api/v2/events?hostId=7',
    );
    await storage.write('event_list', page.toJson());
    await storage.write('last_update', DateTime.now().millisecondsSinceEpoch);
    await storage.write('request_url', page.reqUrl);
    for (final uid in ['A', 'B', null]) {
      expect(cache.getEvents(uid), isNull);
      expect(cache.getEventsPath(uid), isNull);
    }

    await cache.saveEvents('A', page);
    expect(cache.getEventsPath('A'), '/v2/events?hostId=7');
    final response = Completer<EventsResponse>();
    var activeUid = 'A';
    final refresh = cache.refresh(
      uid: activeUid,
      isCurrent: () => activeUid == 'A',
      load: (path) {
        expect(path, '/v2/events?hostId=7');
        return response.future;
      },
    );
    activeUid = 'B';
    response.complete(page.copyWith(events: [const Event(id: 1)]));
    await refresh;
    expect(cache.getEvents('A')?.events.single.id, 7);
    expect(cache.getEvents('B'), isNull);

    await cache.refresh(
      uid: 'A',
      isCurrent: () => true,
      load: (_) async => page.copyWith(events: [const Event(id: 2)]),
    );
    expect(cache.getEvents('A')?.events.single.id, 2);
    expect(storage.hasData('event_list'), isFalse);
  });

  testWidgets(
    'host card exposes a tappable organizer and falls back without a logo',
    (tester) async {
      var tapped = false;
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EventHostCard(host: host, onTap: () => tapped = true),
          ),
        ),
      );
      expect(find.byIcon(Icons.business_outlined), findsOneWidget);
      expect(find.bySemanticsLabel('${host.name}의 행사 목록 보기'), findsOneWidget);
      await tester.tap(find.text(host.name));
      expect(tapped, isTrue);

      // One without a list of events only names the organizer.
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: EventHostCard(host: host)),
        ),
      );
      expect(find.bySemanticsLabel(host.name), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets(
    'selected organizer is visible and can be removed from the list',
    (tester) async {
      filters.updateFilter(const SearchFilter(host: host));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: HomeHeader(controller: controller)),
        ),
      );
      expect(find.text(host.name), findsOneWidget);
      await tester.tap(find.byTooltip('주최 필터 해제'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => pumpEventQueue());
      expect(filters.filter.host, isNull);
      expect(find.text(host.name), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
