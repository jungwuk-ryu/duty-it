import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/event_card.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  bool isLoggined() => true;
  @override
  Future<AppUser?> ensureAppUserLoaded() async => const AppUser(id: 1);
}

class _Analytics extends Fake implements FirebaseAnalytics {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #logEvent) return Future<void>.value();
    return super.noSuchMethod(invocation);
  }
}

class _Home extends HomeViewController {
  _Home() : super(analytics: _Analytics());
  final toggles = <Completer<bool>>[];

  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  Future<bool> toggleBookmark(Event event) {
    final toggle = Completer<bool>();
    toggles.add(toggle);
    return toggle.future;
  }
}

class _Jobs extends JobViewController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Bookmarks extends BookmarkViewController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Filters extends SearchFilterService {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Main extends GetxController implements MainViewController {
  @override
  RxInt pageIndex = 2.obs;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api extends ApiClient {
  final jobToggles = <Completer<RequestResult<bool>>>[];
  final bookmarkedEvents = <Event>[];

  @override
  void onInit() {}

  @override
  Future<RequestResult<bool>> toggleJobBookmark(int jobPostingId) {
    final toggle = Completer<RequestResult<bool>>();
    jobToggles.add(toggle);
    return toggle.future;
  }

  @override
  Future<RequestResult<EventsResponse>> getEvents({
    String? cursor,
    bool finished = false,
    bool bookmarked = false,
    int size = 10,
    String field = 'CREATED_AT',
    required List<EventType> types,
    int? hostId,
    String? searchKeyword,
    bool recruitingOnly = false,
    DateTime? eventDateFrom,
    DateTime? eventDateTo,
    DateTime? recruitmentDateFrom,
    DateTime? recruitmentDateTo,
  }) async => RequestSuccess(
    EventsResponse(
      events: finished ? const [] : List.of(bookmarkedEvents),
      pageInfo: const EventsPageInfo(
        hasNext: false,
        nextCursor: null,
        pageSize: 5,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final storage = Directory.systemTemp.createTempSync('duit-bookmark-sync-');
  late _Api api;
  late _Home home;
  late _Jobs jobs;
  late _Bookmarks bookmarks;

  setUpAll(() {
    // The home controller opens its list cache when it is created.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, (_) async => storage.path);
  });
  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(paths, null);
    storage.deleteSync(recursive: true);
  });

  setUp(() {
    Get.testMode = true;
    Get.put<AuthService>(_Auth());
    Get.put<SearchFilterService>(_Filters());
    api = Get.put<ApiClient>(_Api()) as _Api;
    home = Get.put<HomeViewController>(_Home()) as _Home;
    jobs = Get.put<JobViewController>(_Jobs()) as _Jobs;
    bookmarks = Get.put<BookmarkViewController>(_Bookmarks()) as _Bookmarks;
  });
  tearDown(Get.reset);

  test('a double tap on a bookmarked job sends one toggle', () async {
    final job = const JobPosting(id: 7, isBookmarked: true).obs;
    bookmarks.jobPagingState = PagingState<String?, Rx<JobPosting>>(
      pages: [
        [job],
      ],
      keys: const [null],
      hasNextPage: false,
      isLoading: false,
    );

    final first = bookmarks.unbookmarkJob(job);
    await bookmarks.unbookmarkJob(job);
    await Future<void>.delayed(Duration.zero);
    expect(api.jobToggles, hasLength(1));
    // Nothing leaves the list before the server confirms.
    expect(bookmarks.jobPagingState.items, [job]);

    api.jobToggles.single.complete(RequestSuccess(false));
    await first;
    expect(bookmarks.jobPagingState.items, isEmpty);
  });

  test('a failed unbookmark keeps the event in the bookmark list', () async {
    final event = const Event(id: 3, isBookmarked: true).obs;
    bookmarks.eventPagingState = PagingState<String?, Rx<Event>>(
      pages: [
        [event],
      ],
      keys: const [null],
      hasNextPage: false,
      isLoading: false,
    );

    final first = bookmarks.unbookmarkEvent(event);
    await bookmarks.unbookmarkEvent(event);
    expect(home.toggles, hasLength(1));
    expect(bookmarks.eventPagingState.items, [event]);

    // The toggle reports the unchanged state when the request fails.
    home.toggles.single.complete(true);
    await first;
    expect(bookmarks.eventPagingState.items, [event]);
    expect(event.value.isBookmarked, isTrue);
  });

  test(
    'a bookmark from a detail copy reaches the home and job lists',
    () async {
      final listed = const Event(id: 5).obs;
      home.pagingState = PagingState<String?, EventCard>(
        pages: [
          [EventCard(eventRx: listed)],
        ],
        keys: const [null],
        hasNextPage: false,
        isLoading: false,
      );
      final listedJob = const JobPosting(id: 9).obs;
      jobs.pagingState = PagingState<String?, Rx<JobPosting>>(
        pages: [
          [listedJob],
        ],
        keys: const [null],
        hasNextPage: false,
        isLoading: false,
      );

      // A deep link or notification opens its own copy of the posting.
      final eventCopy = const Event(id: 5).obs;
      final bookmarking = home.onBookmarkButtonClick(eventCopy);
      home.toggles.single.complete(true);
      await bookmarking;
      final jobCopy = const JobPosting(id: 9).obs;
      final jobBookmarking = jobs.onBookmarkButtonClick(jobCopy);
      await Future<void>.delayed(Duration.zero);
      api.jobToggles.single.complete(RequestSuccess(true));
      await jobBookmarking;

      expect(listed.value.isBookmarked, isTrue);
      expect(listedJob.value.isBookmarked, isTrue);
    },
  );

  test(
    'bookmarking again from a detail opened here restores the item',
    () async {
      Get.put<MainViewController>(_Main());
      bookmarks.selectedTab = BookmarkContentTab.event;
      const event = Event(id: 4, isBookmarked: true);
      api.bookmarkedEvents.add(event);
      await bookmarks.fetchNextEventPage(clearPage: true);
      final shown = bookmarks.eventPagingState.items!.single;

      final removing = bookmarks.unbookmarkEvent(shown);
      home.toggles.last.complete(false);
      await removing;
      api.bookmarkedEvents.clear();
      expect(bookmarks.eventPagingState.items, isEmpty);

      api.bookmarkedEvents.add(event);
      final restoring = bookmarks.unbookmarkEvent(shown);
      home.toggles.last.complete(true);
      await restoring;
      await Future<void>.delayed(Duration.zero);
      expect(
        bookmarks.eventPagingState.items?.map((eventRx) => eventRx.value.id),
        [4],
      );
    },
  );
}
