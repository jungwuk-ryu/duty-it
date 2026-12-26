import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_firebase_auth.dart';

class _Analytics extends Fake implements FirebaseAnalytics {
  final searches = <String>[];

  @override
  Future<void> logSearch({
    required String searchTerm,
    int? numberOfNights,
    int? numberOfRooms,
    int? numberOfPassengers,
    String? origin,
    String? destination,
    String? startDate,
    String? endDate,
    String? travelClass,
    Map<String, Object>? parameters,
    AnalyticsCallOptions? callOptions,
  }) async => searches.add(searchTerm);

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

class _Auth extends AuthService {
  bool signedIn = true;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => signedIn;
}

typedef _Request = ({
  String? cursor,
  VolunteerSortingType? sort,
  Iterable<VolunteerCategory> categories,
  VolunteerEligibility eligibility,
  Iterable<WorkRegion> regions,
  Iterable<DateTime> dates,
  Iterable<Weekday> weekdays,
  bool includeUpcoming,
  String? keyword,
});

class _Api extends ApiClient {
  _Api() : super(currentFirebaseUser: () => null);

  final requests = <_Request>[];
  final pages = <Completer<RequestResult<VolunteerProgramPage>>>[];
  final bookmarks = <Completer<RequestResult<bool>>>[];

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<RequestResult<VolunteerProgramPage>> getVolunteers({
    String? cursor,
    int size = 20,
    VolunteerSortingType sort = VolunteerSortingType.deadline,
    Iterable<VolunteerCategory> categories = const [],
    VolunteerEligibility eligibility = VolunteerEligibility.all,
    Iterable<WorkRegion> regions = const [],
    Iterable<DateTime> dates = const [],
    Iterable<Weekday> weekdays = const [],
    Iterable<VolunteerTimeSlot> timeSlots = const [],
    bool? online,
    bool includeUpcoming = true,
    String? keyword,
    int? organizationId,
  }) {
    requests.add((
      cursor: cursor,
      sort: sort,
      categories: categories,
      eligibility: eligibility,
      regions: regions,
      dates: dates,
      weekdays: weekdays,
      includeUpcoming: includeUpcoming,
      keyword: ApiClient.volunteerSearchKeyword(keyword),
    ));
    final page = Completer<RequestResult<VolunteerProgramPage>>();
    pages.add(page);
    return page.future;
  }

  void respond(int index, List<int> ids, {String? next, bool? hasNext}) =>
      pages[index].complete(
        RequestSuccess(
          VolunteerProgramPage(
            programs: [for (final id in ids) _program(id)],
            pageInfo: CursorPageInfo(
              hasNext: hasNext ?? next != null,
              nextCursor: next,
              pageSize: ids.length,
            ),
          ),
        ),
      );

  @override
  Future<RequestResult<bool>> toggleVolunteerBookmark(int programId) {
    final response = Completer<RequestResult<bool>>();
    bookmarks.add(response);
    return response.future;
  }
}

/// As many as show at once: with fewer, the list asks for more first.
final _tenIds = [for (var id = 1; id <= 10; id++) id];

VolunteerProgram _program(int id) => VolunteerProgram(
  id: id,
  title: '봉사 $id',
  organization: const VolunteerOrganizationRef(id: 1, name: '기관'),
  category: VolunteerCategory.nursing,
  status: VolunteerStatus.open,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late _Auth auth;
  late FakeFirebaseAuth firebaseAuth;
  late _Analytics analytics;
  late VolunteerFeedController feed;

  setUpAll(() async {
    await LocalBox.init(VolunteerFilterService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await LocalBox(VolunteerFilterService.storageBoxName).erase();
    Get.put<AppSettingsService>(FakeAppSettings());
    Get.put(VolunteerFilterService());
    auth = Get.put<AuthService>(_Auth()) as _Auth;
    api = _Api();
    Get.put<ApiClient>(api);
    firebaseAuth = FakeFirebaseAuth()..signInAs('nurse');
    analytics = _Analytics();
    feed = Get.put(
      VolunteerFeedController(auth: firebaseAuth, analytics: analytics),
    );
  });

  tearDown(() {
    // A reset alone leaves it listening for the app to come back.
    Get.delete<VolunteerFeedController>();
    Get.reset();
  });

  List<int> shownIds() => [
    for (final program in feed.pagingState.items ?? const []) program.value.id,
  ];

  test('loads nothing until the list is first shown', () async {
    await pumpEventQueue();
    expect(api.requests, isEmpty);
    feed.ensureStarted();
    feed.ensureStarted();
    await pumpEventQueue();
    expect(api.requests, hasLength(1));
    expect(api.requests.single.sort, VolunteerSortingType.deadline);
    expect(api.requests.single.cursor, isNull);
  });

  test('pages follow the server cursor and stop where it stalls', () async {
    feed.ensureStarted();
    await pumpEventQueue();
    api.respond(0, _tenIds, next: 'c1');
    await pumpEventQueue();
    expect(shownIds(), _tenIds);
    expect(feed.pagingState.hasNextPage, isTrue);

    final second = feed.fetchNextPage();
    await pumpEventQueue();
    expect(api.requests.last.cursor, 'c1');
    api.respond(1, [11], next: 'c2');
    await pumpEventQueue();
    expect(api.requests.last.cursor, 'c2');
    // A cursor that does not move would ask for the same page forever.
    api.respond(2, [12], next: 'c2', hasNext: true);
    await second;
    expect(shownIds(), [..._tenIds, 11, 12]);
    expect(feed.pagingState.hasNextPage, isFalse);
  });

  test('a list that a refresh shows to have ended takes no more', () async {
    feed.ensureStarted();
    await pumpEventQueue();
    api.respond(0, _tenIds, next: 'c1');
    await pumpEventQueue();

    // Scrolled to the end while the list, still shown, is fetched again.
    final refresh = feed.refreshFeed();
    final more = feed.fetchNextPage();
    await pumpEventQueue();
    api.respond(1, [1]);
    await refresh;
    await pumpEventQueue();
    expect(api.requests, hasLength(2));
    await more;
    expect(shownIds(), [1]);
  });

  test('a search waits for two letters, then reloads once', () async {
    feed.ensureStarted();
    await pumpEventQueue();
    api.respond(0, [1]);
    await pumpEventQueue();

    feed.searchTextEditingController.text = '간';
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(api.requests, hasLength(1));

    feed.searchTextEditingController.text = ' 간호 ';
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(api.requests, hasLength(2));
    expect(api.requests.last.keyword, '간호');
    expect(analytics.searches, ['간호']);

    // Only spaces changed: the server would answer the same.
    feed.searchTextEditingController.text = '간호  ';
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(api.requests, hasLength(2));
  });

  test('a new filter or order reloads a list on screen', () async {
    feed.ensureStarted();
    await pumpEventQueue();
    api.respond(0, [1]);
    await pumpEventQueue();

    Get.find<VolunteerFilterService>().updateFilter(
      const VolunteerFilter(
        eligibility: VolunteerEligibility.nursingStudent,
        regions: {WorkRegion.seoul},
        includeUpcoming: false,
      ),
    );
    await pumpEventQueue();
    expect(api.requests, hasLength(2));
    expect(api.requests.last.eligibility, VolunteerEligibility.nursingStudent);
    expect(api.requests.last.regions, [WorkRegion.seoul]);
    expect(api.requests.last.includeUpcoming, isFalse);

    // Requests go one at a time; the order waits for the filter's answer,
    // which then no longer shows.
    feed.sortingType = VolunteerSortingType.latest;
    await pumpEventQueue();
    expect(api.requests, hasLength(2));
    api.respond(1, [2]);
    await pumpEventQueue();
    expect(api.requests, hasLength(3));
    expect(api.requests.last.sort, VolunteerSortingType.latest);
    expect(Get.find<AppSettingsService>().volunteerSortingType.value, 'latest');
    api.respond(2, [3]);
    await pumpEventQueue();
    expect(shownIds(), [3]);
  });

  test('what the conditions before had found is gone at once', () async {
    feed.ensureStarted();
    await pumpEventQueue();
    api.respond(0, _tenIds, next: 'c1');
    await pumpEventQueue();
    // More of it is on its way, which the next request waits for.
    final more = feed.fetchNextPage();
    await pumpEventQueue();

    feed.applyFilter(const VolunteerFilter(regions: {WorkRegion.seoul}));
    await pumpEventQueue();
    expect(api.requests, hasLength(2));
    expect(shownIds(), isEmpty);
    expect(feed.pagingState.isLoading, isTrue);

    api.respond(1, [11]);
    await more;
    await pumpEventQueue();
    expect(shownIds(), isEmpty);
    api.respond(2, [21]);
    await pumpEventQueue();
    expect(shownIds(), [21]);
  });

  group('with a day the person is free', () {
    // Noon in Korea, on a Sunday.
    setUp(() => VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 3));
    tearDown(() => VolunteerListing.clock = DateTime.now);
    final tomorrow = DateTime.utc(2026, 12, 28);
    final filter = VolunteerFilter(
      freeTime: VolunteerFreeTime(days: {tomorrow}),
    );

    test('the list goes on to the programs nobody can tell it of', () async {
      feed.applyFilter(filter);
      feed.ensureStarted();
      await pumpEventQueue();
      expect(api.requests.single.dates, {tomorrow});
      expect(api.requests.single.weekdays, {Weekday.monday});
      api.respond(0, []);
      await pumpEventQueue();
      expect(api.requests.last.dates, {tomorrow});
      expect(api.requests.last.weekdays, isEmpty);
      // The state has no key for "nothing yet": the list still loads.
      expect(feed.pagingState.isLoading, isTrue);
      api.respond(1, [1, 2]);
      await pumpEventQueue();
      expect(shownIds(), [1, 2]);
      expect(feed.pagingState.hasNextPage, isFalse);
    });

    testWidgets('it moves on with the calendar once back in the app', (
      tester,
    ) async {
      feed.applyFilter(filter);
      feed.ensureStarted();
      await tester.pump();
      api.respond(0, []);
      await tester.pump();
      api.respond(1, _tenIds);
      await tester.pump();
      expect(feed.today, DateTime.utc(2026, 12, 27));

      void leaveAndReturn() {
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
      }

      final asked = api.requests.length;
      leaveAndReturn();
      await tester.pump();
      expect(api.requests, hasLength(asked), reason: 'the same day');

      VolunteerListing.clock = () => DateTime.utc(2026, 12, 28, 16);
      leaveAndReturn();
      await tester.pump();
      expect(feed.today, DateTime.utc(2026, 12, 29));
      expect(feed.filter, const VolunteerFilter(), reason: 'its day is over');
      expect(api.requests, hasLength(asked + 1));
      expect(api.requests.last.dates, isEmpty);
    });
  });

  test('another account reloads the list with its bookmarks', () async {
    feed.ensureStarted();
    await pumpEventQueue();
    api.respond(0, [1]);
    await pumpEventQueue();

    firebaseAuth.signInAs('student');
    await pumpEventQueue();
    expect(api.requests, hasLength(2));
    // The answer for the account before arrives too late to show.
    api.respond(1, [2]);
    await pumpEventQueue();
    expect(shownIds(), [2]);
  });

  test('a bookmark shows at once and settles on the answer', () async {
    feed.ensureStarted();
    await pumpEventQueue();
    api.respond(0, [1]);
    await pumpEventQueue();
    final programRx = feed.pagingState.items!.single;

    final toggle = feed.onBookmarkButtonClick(programRx);
    expect(programRx.value.isBookmarked, isTrue);
    // A second tap while the first is on its way changes nothing.
    await feed.onBookmarkButtonClick(programRx);
    expect(api.bookmarks, hasLength(1));
    api.bookmarks.single.complete(RequestSuccess(true));
    await toggle;
    expect(programRx.value.isBookmarked, isTrue);

    feed.applyVolunteerBookmark(1, false);
    expect(programRx.value.isBookmarked, isFalse);
  });

  test('a page asked for before a bookmark was set still has it', () async {
    feed.ensureStarted();
    await pumpEventQueue();
    api.respond(0, _tenIds, next: 'c1');
    await pumpEventQueue();

    final more = feed.fetchNextPage();
    await pumpEventQueue();
    // On a page of their own, such as the program's details.
    feed
      ..applyVolunteerBookmark(1, true)
      ..applyVolunteerBookmark(12, true);
    api.respond(1, [11, 12]);
    await more;
    expect(
      [
        for (final program in feed.pagingState.items!)
          if (program.value.isBookmarked) program.value.id,
      ],
      [1, 12],
    );
  });

  test('a bookmark the server refuses goes back', () async {
    final programRx = _program(5).obs;
    // The snackbar that says so needs an app; none runs here.
    await runZonedGuarded(() async {
      final toggle = feed.onBookmarkButtonClick(programRx);
      expect(programRx.value.isBookmarked, isTrue);
      api.bookmarks.single.complete(RequestFail(null));
      await toggle;
    }, (_, _) {});
    expect(programRx.value.isBookmarked, isFalse);
  });

  test('a guest is asked to sign in before saving', () async {
    auth.signedIn = false;
    final programRx = _program(5).obs;
    await feed.onBookmarkButtonClick(programRx);
    expect(api.bookmarks, isEmpty);
    expect(programRx.value.isBookmarked, isFalse);
  });
}
