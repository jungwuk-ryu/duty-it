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
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/home/cache/home_view_cache.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/views/home_view.dart';
import 'package:duty_it/app/modules/home/widgets/no_search_item_indicator.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/shown_text.dart';

class _Analytics extends Fake implements FirebaseAnalytics {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => false;
}

/// The tabs' controller, without the services it readies once shown.
class _Main extends MainViewController {
  @override
  // ignore: must_call_super
  void onReady() {}
}

class _Api extends ApiClient {
  _Api() : super(currentFirebaseUser: () => null);

  /// The lists asked for, in order.
  final calls = <HomeFeed>[];

  /// What answers wait for, when a test wants to look at the page meanwhile.
  Completer<void>? held;
  bool isDown = false;

  Future<void> _answer(HomeFeed feed) async {
    calls.add(feed);
    await held?.future;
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
    bool recruitingOnly = false,
    DateTime? eventDateFrom,
    DateTime? eventDateTo,
    DateTime? recruitmentDateFrom,
    DateTime? recruitmentDateTo,
  }) async {
    await _answer(HomeFeed.event);
    if (isDown) return RequestFail(null);
    return RequestSuccess(
      EventsResponse(
        // The one event takes no applications.
        events: finished || recruitingOnly
            ? const []
            : const [Event(id: 1, title: '간호 리더십 세미나')],
        pageInfo: const EventsPageInfo(
          hasNext: false,
          nextCursor: null,
          pageSize: 1,
        ),
      ),
    );
  }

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
  }) async {
    await _answer(HomeFeed.volunteer);
    if (isDown) return RequestFail(null);
    return RequestSuccess(
      VolunteerProgramPage(
        programs: const [
          VolunteerProgram(
            id: 7,
            title: '무료 진료소 간호 봉사',
            organization: VolunteerOrganizationRef(id: 3, name: '서울 무료진료소'),
            category: VolunteerCategory.nursing,
            status: VolunteerStatus.open,
            region: WorkRegion.seoul,
            sigungu: '종로구',
          ),
        ],
        pageInfo: const CursorPageInfo(
          hasNext: false,
          nextCursor: null,
          pageSize: 1,
        ),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeAppSettings settings;
  late _Api api;

  setUpAll(() async {
    await LocalBox.init(SearchFilterService.storageBoxName);
    await LocalBox.init(HomeViewCache.boxName);
    await LocalBox.init(VolunteerFilterService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await LocalBox(SearchFilterService.storageBoxName).erase();
    await LocalBox(HomeViewCache.boxName).erase();
    await LocalBox(VolunteerFilterService.storageBoxName).erase();
    settings =
        Get.put<AppSettingsService>(FakeAppSettings()) as FakeAppSettings;
    Get.put<AuthService>(_Auth());
    Get.put(SearchFilterService());
    Get.put(VolunteerFilterService());
    api = Get.put<ApiClient>(_Api()) as _Api;
    Get.put<MainViewController>(_Main());
    final auth = FakeFirebaseAuth();
    Get.put(VolunteerFeedController(auth: auth, analytics: _Analytics()));
    Get.put(HomeViewController(analytics: _Analytics(), auth: auth))
            .loadEventListFromCache =
        false;
  });
  tearDown(Get.reset);

  Future<void> pumpHome(
    WidgetTester tester, {
    bool dark = false,
    TargetPlatform platform = TargetPlatform.android,
  }) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: (dark ? AppTheme.dark : AppTheme.light).copyWith(
          platform: platform,
        ),
        // As in main.dart, where snackbars find an overlay above the navigator.
        builder: (_, child) =>
            Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
        home: const Scaffold(body: HomeView()),
      ),
    );
    await tester.pumpAndSettle();
  }

  int shownTab(WidgetTester tester) =>
      tester.widget<TabBar>(find.byType(TabBar)).controller!.index;

  Finder tab(String title) =>
      find.descendant(of: find.byType(TabBar), matching: find.text(title));

  for (final dark in [false, true]) {
    testWidgets('the events and volunteering lists switch in place '
        '(dark $dark)', (tester) async {
      await pumpHome(tester, dark: dark);
      expect(tester.takeException(), isNull);
      expect(find.text('간호 리더십 세미나'), findsOneWidget);
      expect(shownTab(tester), 0);

      await tester.tap(tab('봉사'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(settings.homeFeed.value, 'volunteer');
      expect(shownTab(tester), 1);
      expect(findText('무료 진료소 간호 봉사'), findsOneWidget);
      expect(find.text('간호 리더십 세미나'), findsNothing);

      await tester.tap(tab('행사'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(shownTab(tester), 0);
      expect(find.text('간호 리더십 세미나'), findsOneWidget);
    });
  }

  testWidgets('the search scrolls away under the app bar, which stays', (
    tester,
  ) async {
    // Short enough for the one event to scroll the search out of the way.
    tester.view.physicalSize = const Size(402, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: HomeView()),
      ),
    );
    await tester.pumpAndSettle();
    final bar = tester.getTopLeft(find.text('듀잇'));
    final search = find.text('찾으시는 행사가 있나요?');
    final searchTop = tester.getTopLeft(search).dy;
    expect(searchTop, greaterThan(DuitTopAppBar.height));

    final scroll = Get.find<HomeViewController>().scrollController;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(scroll.offset, greaterThan(0));
    expect(tester.getTopLeft(find.text('듀잇')), bar);
    // The search moved with the list, on under the bar.
    expect(tester.getTopLeft(search).dy, searchTop - scroll.offset);
    expect(tester.getTopLeft(search).dy, lessThan(DuitTopAppBar.height));
  });

  testWidgets('the events filter button is on for what chips below it say', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final filters = Get.find<SearchFilterService>();
    await pumpHome(tester);
    for (final (filter, chips) in [
      (const SearchFilter(), 0),
      // The switch shows this one.
      (const SearchFilter(recruitment: RecruitmentFilter.open), 0),
      (const SearchFilter(showEnded: false), 1),
      (
        const SearchFilter(
          typeCodes: {'SEMINAR'},
          host: Host(id: 60, name: '별빛학회'),
        ),
        2,
      ),
    ]) {
      filters.updateFilter(filter);
      await tester.pumpAndSettle();
      expect(find.byType(Chip), findsNWidgets(chips));
      expect(
        tester.getSemantics(find.byTooltip('필터')),
        isSemantics(isSelected: chips > 0),
        reason: '${filter.toJson()}',
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('신청할 수 있는 행사만')),
        isSemantics(isToggled: filter.onlyRecruiting, hasTapAction: true),
      );
    }
    semantics.dispose();
  });

  testWidgets('conditions that leave no event are let go of in one tap', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(find.text('신청 가능'));
    await tester.pumpAndSettle();
    expect(find.text('간호 리더십 세미나'), findsNothing);
    expect(findText('조건에 맞는 행사가 없어요'), findsOneWidget);
    await tester.tap(find.text('조건 모두 지우기'));
    await tester.pumpAndSettle();
    expect(find.text('간호 리더십 세미나'), findsOneWidget);

    // As are those a search was kept to.
    await tester.tap(find.text('신청 가능'));
    await tester.enterText(find.byType(TextField), '리더십');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(findText('찾는 행사가 없어요'), findsOneWidget);
    await tester.tap(find.text('모든 행사에서 찾기'));
    await tester.pumpAndSettle();
    expect(find.text('간호 리더십 세미나'), findsOneWidget);
    expect(find.text('리더십'), findsOneWidget);
  });

  testWidgets('a search left for a host loads the list once', (tester) async {
    await pumpHome(tester);
    final home = Get.find<HomeViewController>();
    home.searchTextEditingController.text = '세미나';
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final before = api.calls.length;

    // The events under way, then those that ended.
    home.showHostEvents(const Host(id: 60, name: '한국재활간호학회'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(home.searchQuery.value, isEmpty);
    expect(api.calls, hasLength(before + 2));
  });

  group('a pull', () {
    final spinner = find.byWidgetPredicate(
      (widget) =>
          widget is CupertinoActivityIndicator ||
          widget is CircularProgressIndicator,
    );
    const titles = {
      HomeFeed.event: '간호 리더십 세미나',
      HomeFeed.volunteer: '무료 진료소 간호 봉사',
    };

    Future<void> reload(HomeFeed feed) => switch (feed) {
      HomeFeed.event => Get.find<HomeViewController>().fetchNextPage(
        clearPage: true,
      ),
      HomeFeed.volunteer => Get.find<VolunteerFeedController>().fetchNextPage(
        clearPage: true,
      ),
    };

    /// Pulls the list down far enough to fetch it again, and lets go.
    Future<void> pull(WidgetTester tester) async {
      final finger = await tester.startGesture(const Offset(200, 300));
      for (var step = 0; step < 20; step++) {
        await finger.moveBy(const Offset(0, 16));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(spinner, findsOneWidget);
      await finger.up();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      for (final MapEntry(key: feed, value: title) in titles.entries) {
        testWidgets('fetches the ${feed.name} list again on ${platform.name}', (
          tester,
        ) async {
          await pumpHome(tester, platform: platform);
          await tester.tap(tab(feed.title));
          await tester.pumpAndSettle();
          final item = findText(title);
          final itemTop = tester.getTopLeft(item).dy;
          expect(spinner, findsNothing);

          api.calls.clear();
          final answer = api.held = Completer<void>();
          await pull(tester);
          // The list stays, below the one spinner, until the new one is here.
          expect(api.calls, [feed]);
          expect(item, findsOneWidget);
          expect(
            tester.getTopLeft(spinner).dy,
            greaterThanOrEqualTo(DuitTopAppBar.height),
          );
          expect(
            tester.getBottomLeft(spinner).dy,
            lessThan(tester.getTopLeft(item).dy),
          );

          answer.complete();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(spinner, findsNothing);
          expect(tester.getTopLeft(item).dy, itemTop);
        });
      }
    }

    for (final MapEntry(key: feed, value: title) in titles.entries) {
      testWidgets('does not call the ${feed.name} list empty before it is '
          'known', (tester) async {
        await pumpHome(tester, platform: TargetPlatform.iOS);
        await tester.tap(tab(feed.title));
        await tester.pumpAndSettle();
        api.isDown = true;
        await reload(feed);
        // Debug builds tell of the failure in a snackbar.
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        final nothing = find.byWidgetPredicate(
          (widget) =>
              widget is AppNormalButton ||
              widget is NoSearchItemIndicator ||
              widget is EmptyStateMessage,
        );
        expect(nothing, findsWidgets);

        api.isDown = false;
        final answer = api.held = Completer<void>();
        await pull(tester);
        expect(nothing, findsNothing);

        answer.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(findText(title), findsOneWidget);
      });

      testWidgets('while the ${feed.name} list loads does not list it twice', (
        tester,
      ) async {
        // Nothing comes after the one page, not even events that are over.
        Get.find<SearchFilterService>().updateFilter(
          const SearchFilter(showEnded: false),
        );
        await pumpHome(tester, platform: TargetPlatform.iOS);
        await tester.tap(tab(feed.title));
        await tester.pumpAndSettle();
        final first = api.held = Completer<void>();
        unawaited(reload(feed));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(findText(title), findsNothing);

        final second = api.held = Completer<void>();
        await pull(tester);
        first.complete();
        await tester.pump();
        second.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(findText(title), findsOneWidget);
      });
    }
  });

  testWidgets('the volunteer list opened from elsewhere moves the tab', (
    tester,
  ) async {
    await pumpHome(tester);
    expect(shownTab(tester), 0);

    Get.find<HomeViewController>().showVolunteerFeed();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(shownTab(tester), 1);
    expect(findText('무료 진료소 간호 봉사'), findsOneWidget);
  });
}
