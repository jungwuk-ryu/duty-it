import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/event_card.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import '../../../helpers/fake_firebase_auth.dart';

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
  _Home() : super(analytics: _Analytics(), auth: FakeFirebaseAuth());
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

class _JobFilters extends JobFilterService {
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

  /// Pages a test answers itself, in place of [bookmarkedEvents].
  final eventPages = <Completer<RequestResult<EventsResponse>>>[];
  final jobPages = <Completer<RequestResult<JobPostingsResponse>>>[];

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
    EventTypeQuery types = EventTypeQuery.all,
    int? hostId,
    String? searchKeyword,
    bool recruitingOnly = false,
    DateTime? eventDateFrom,
    DateTime? eventDateTo,
    DateTime? recruitmentDateFrom,
    DateTime? recruitmentDateTo,
  }) async {
    if (eventPages.isNotEmpty) return eventPages.removeAt(0).future;
    return _events(finished ? const [] : List.of(bookmarkedEvents));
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
  }) => jobPages.removeAt(0).future;
}

RequestResult<EventsResponse> _events(List<Event> events, {String? next}) =>
    RequestSuccess(
      EventsResponse(
        events: events,
        pageInfo: EventsPageInfo(
          hasNext: next != null,
          nextCursor: next,
          pageSize: 5,
        ),
      ),
    );

RequestResult<JobPostingsResponse> _postings(List<int> ids, {String? next}) =>
    RequestSuccess(
      JobPostingsResponse(
        jobs: [for (final id in ids) JobPosting(id: id, isBookmarked: true)],
        pageInfo: CursorPageInfo(
          hasNext: next != null,
          nextCursor: next,
          pageSize: 10,
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late _Home home;
  late _Jobs jobs;
  late _Bookmarks bookmarks;

  setUp(() {
    Get.testMode = true;
    Get.put<AuthService>(_Auth());
    Get.put<SearchFilterService>(_Filters());
    Get.put<JobFilterService>(_JobFilters());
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

  group('a bookmark let go while a page loads', () {
    List<int>? events() => bookmarks.eventPagingState.items
        ?.map((eventRx) => eventRx.value.id)
        .toList();
    List<int>? postings() =>
        bookmarks.jobPagingState.items?.map((jobRx) => jobRx.value.id).toList();
    Completer<RequestResult<EventsResponse>> eventPage() {
      final page = Completer<RequestResult<EventsResponse>>();
      api.eventPages.add(page);
      return page;
    }

    Completer<RequestResult<JobPostingsResponse>> jobPage() {
      final page = Completer<RequestResult<JobPostingsResponse>>();
      api.jobPages.add(page);
      return page;
    }

    const first = Event(id: 1, isBookmarked: true);
    const second = Event(id: 2, isBookmarked: true);
    const third = Event(id: 3, isBookmarked: true);

    test('an empty first page does not hide older saved items', () async {
      final eventAnswer = eventPage();
      eventPage().complete(_events([second]));
      final jobAnswer = jobPage();
      jobPage().complete(_postings([2]));
      final loadingEvents = bookmarks.fetchNextEventPage(clearPage: true);
      final loadingJobs = bookmarks.fetchNextJobPage(clearPage: true);
      await Future<void>.delayed(Duration.zero);
      BookmarkSync.event(1, false);
      BookmarkSync.job(1, false);
      eventAnswer.complete(_events([first], next: 'more'));
      jobAnswer.complete(_postings([1], next: 'more'));
      await Future.wait([loadingEvents, loadingJobs]);
      expect(events(), [2]);
      expect(postings(), [2]);
    });

    test('removing the last visible item loads older bookmarks', () async {
      eventPage().complete(_events([first], next: 'more'));
      eventPage().complete(_events([second]));
      jobPage().complete(_postings([1], next: 'more'));
      jobPage().complete(_postings([2]));
      await bookmarks.fetchNextEventPage(clearPage: true);
      await bookmarks.fetchNextJobPage(clearPage: true);
      BookmarkSync.event(1, false);
      BookmarkSync.job(1, false);
      await pumpEventQueue();
      expect(events(), [2]);
      expect(postings(), [2]);
    });

    test('repeated cursors keep the previous pages for retry', () async {
      for (final cursor in ['a', 'b', 'a']) {
        eventPage().complete(_events([first], next: cursor));
        jobPage().complete(_postings([1], next: cursor));
        await bookmarks.fetchNextEventPage(clearPage: events() == null);
        await bookmarks.fetchNextJobPage(clearPage: postings() == null);
      }
      expect(bookmarks.eventPagingState.keys, ['a', 'b']);
      expect(bookmarks.jobPagingState.keys, ['a', 'b']);
      expect(bookmarks.eventPagingState.error, isNotNull);
      expect(bookmarks.jobPagingState.error, isNotNull);
      eventPage().complete(_events([second]));
      jobPage().complete(_postings([2]));
      await bookmarks.fetchNextEventPage();
      await bookmarks.fetchNextJobPage();
      expect(events()?.last, 2);
      expect(postings()?.last, 2);
    });

    test('leaves the events for good', () async {
      eventPage().complete(_events([first, second], next: 'more'));
      await bookmarks.fetchNextEventPage(clearPage: true);

      final next = eventPage();
      final loading = bookmarks.fetchNextEventPage();
      await Future<void>.delayed(Duration.zero);
      BookmarkSync.event(1, false);
      expect(events(), [2]);

      next.complete(_events([third]));
      await loading;
      expect(events(), [2, 3]);
      // Paging goes on from where it was.
      expect(bookmarks.eventPagingState.keys, ['more', null]);
    });

    test('leaves the postings for good', () async {
      jobPage().complete(_postings([1, 2], next: 'more'));
      await bookmarks.fetchNextJobPage(clearPage: true);

      final next = jobPage();
      final loading = bookmarks.fetchNextJobPage();
      await Future<void>.delayed(Duration.zero);
      BookmarkSync.job(1, false);
      expect(postings(), [2]);

      next.complete(_postings([3]));
      await loading;
      expect(postings(), [2, 3]);
      expect(bookmarks.jobPagingState.keys, ['more', null]);
    });

    test('is not brought back by an answer from before', () async {
      final eventAnswer = eventPage();
      final loadingEvents = bookmarks.fetchNextEventPage(clearPage: true);
      final jobAnswer = jobPage();
      final loadingJobs = bookmarks.fetchNextJobPage(clearPage: true);
      await Future<void>.delayed(Duration.zero);

      // Let go on a page opened from another tab.
      BookmarkSync.event(1, false);
      BookmarkSync.job(1, false);
      // Let go and saved again: it stays.
      BookmarkSync.event(2, false);
      BookmarkSync.event(2, true);
      BookmarkSync.job(2, false);
      BookmarkSync.job(2, true);

      eventAnswer.complete(_events([first, second], next: 'more'));
      jobAnswer.complete(_postings([1, 2], next: 'more'));
      await Future.wait([loadingEvents, loadingJobs]);
      expect(events(), [2]);
      expect(postings(), [2]);

      // A later answer knows of the change, and of any since.
      eventPage().complete(_events([first]));
      jobPage().complete(_postings([1]));
      await bookmarks.fetchNextEventPage();
      await bookmarks.fetchNextJobPage();
      expect(events(), [2, 1]);
      expect(postings(), [2, 1]);
    });
  });
}
