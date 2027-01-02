import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/bookmark/views/bookmark_view.dart';
import 'package:duty_it/app/modules/home/widgets/home_tab_button.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/filter_switch.dart';
import 'package:duty_it/app/widgets/sort_menu.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/shown_text.dart';

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  bool isLoggined() => true;
}

class _EventFilters extends SearchFilterService {
  @override
  // In memory, without the kept filter.
  // ignore: must_call_super
  void onInit() {}
}

class _JobFilters extends JobFilterService {
  @override
  // As above.
  // ignore: must_call_super
  void onInit() {}
}

class _Analytics extends Fake implements FirebaseAnalytics {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Bookmarks extends BookmarkViewController {
  @override
  FirebaseAnalytics get analytics => _Analytics();
}

class _Main extends GetxController implements MainViewController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Has an event that has closed and two postings, of which one tells its
/// shifts.
class _Api extends ApiClient {
  /// The server cannot be reached.
  bool isDown = false;
  int jobRequests = 0;

  @override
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
  }) async {
    if (isDown) return RequestFail(null);
    return RequestSuccess(
      EventsResponse(
        events: finished || withoutClosed
            ? const []
            : const [Event(id: 1, title: '간호 리더십 세미나', isBookmarked: true)],
        pageInfo: const EventsPageInfo(
          hasNext: false,
          nextCursor: null,
          pageSize: 5,
        ),
      ),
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
    jobRequests++;
    if (isDown) return RequestFail(null);
    return RequestSuccess(
      JobPostingsResponse(
        jobs: [
          for (final (id, name, hours) in const [
            (1, '별빛병원', '09:00~18:00, 주 5일 근무'),
            (2, '숲속의원', ''),
          ])
            if (workRegions.isEmpty || workRegions.contains(WorkRegion.seoul))
              JobPosting(
                id: id,
                companyName: name,
                title: '외래 간호사',
                workdayWorkhrCont: hours,
                workRegion: WorkRegion.seoul,
                isBookmarked: true,
              ),
        ],
        pageInfo: CursorPageInfo(
          hasNext: false,
          nextCursor: null,
          pageSize: size,
        ),
      ),
    );
  }

  @override
  Future<RequestResult<VolunteerProgramPage>> getVolunteerBookmarks({
    String? cursor,
    int size = 50,
  }) async => RequestSuccess(
    VolunteerProgramPage(
      programs: const [],
      pageInfo: CursorPageInfo(
        hasNext: false,
        nextCursor: null,
        pageSize: size,
      ),
    ),
  );

  @override
  Future<RequestResult<List<Company>>> getBookmarkedCompanies() async =>
      RequestSuccess(const []);

  @override
  Future<RequestResult<List<AppNotification>>> getNotificationList(
    int page, {
    int size = 10,
  }) async => RequestSuccess(const []);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SearchFilterService events;
  late JobFilterService jobs;
  late BookmarkViewController bookmarks;
  late _Api server;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    final api = Get.put<ApiClient>(server = _Api());
    Get.put<AuthService>(_Auth());
    Get.put<AppSettingsService>(FakeAppSettings());
    events = Get.put<SearchFilterService>(_EventFilters());
    jobs = Get.put<JobFilterService>(_JobFilters());
    Get.put(CompanyService(api: () => api, currentUid: () => 'nurse-a'));
    Get.put<MainViewController>(_Main());
    bookmarks = Get.put<BookmarkViewController>(_Bookmarks());
  });
  tearDown(Get.reset);

  Future<void> show(
    WidgetTester tester,
    BookmarkContentTab tab, {
    Size size = const Size(390, 1400),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          // As in main.dart: the snack bars sit above the navigator.
          child: Overlay(
            initialEntries: [OverlayEntry(builder: (_) => child!)],
          ),
        ),
        home: const Scaffold(body: BookmarkView()),
      ),
    );
    bookmarks.selectedTab = tab;
    await bookmarks.refreshCurrent();
    await tester.pumpAndSettle();
  }

  final button = find.byTooltip('필터');
  List<String> chips(WidgetTester tester) => [
    for (final chip in tester.widgetList<Chip>(find.byType(Chip)))
      (chip.label as Text).data!,
  ];

  testWidgets('a filter is beside the search where a tab has one', (
    tester,
  ) async {
    for (final (tab, hasFilter) in [
      (BookmarkContentTab.event, true),
      (BookmarkContentTab.volunteer, false),
      (BookmarkContentTab.job, true),
      (BookmarkContentTab.company, false),
    ]) {
      await show(tester, tab);
      expect(button, hasFilter ? findsOneWidget : findsNothing);
      // Without one the search has all of the width.
      expect(
        tester.getRect(find.byType(HomeSearchBar)).right,
        hasFilter ? tester.getRect(button).left - 8 : 374,
        reason: tab.name,
      );
    }
  });

  testWidgets('the order is beside the tabs, and conditions below them', (
    tester,
  ) async {
    double bottom(Finder finder) => tester.getRect(finder).bottom;
    final tabs = find.byType(HomeTabButton);
    final order = find.byType(SortMenu<JobSortingType>);
    await show(tester, BookmarkContentTab.job);
    final tabLine = tester.getCenter(tabs.first).dy;
    expect(tester.getCenter(order).dy, closeTo(tabLine, .5));
    // Nothing else stands between them and the list.
    expect(tester.getRect(findText('별빛병원')).top - bottom(order), lessThan(32));

    jobs.updateFilter(const JobFilter(workRegions: {WorkRegion.seoul}));
    await tester.pumpAndSettle();
    expect(tester.getCenter(order).dy, closeTo(tabLine, .5));
    expect(tester.getRect(find.byType(Chip)).top, greaterThan(tabLine));

    for (final (tab, name) in const [
      (BookmarkContentTab.volunteer, '봉사 찾기'),
      (BookmarkContentTab.company, '병원 찾기'),
    ]) {
      await show(tester, tab);
      final more = find.widgetWithText(TextButton, '찾기').first;
      expect(tester.getCenter(more).dy, closeTo(tabLine, .5));
      expect(find.bySemanticsLabel(name, skipOffstage: false), findsWidgets);
    }
  });

  testWidgets('each tab shows its own conditions', (tester) async {
    final semantics = tester.ensureSemantics();
    void expectOn(bool isOn) => expect(
      tester.getSemantics(button),
      isSemantics(isSelected: isOn, hasTapAction: true),
    );
    events.updateFilter(SearchFilter(typeCodes: {EventType.SEMINAR.name}));
    await show(tester, BookmarkContentTab.job);
    expect(chips(tester), isEmpty);
    expectOn(false);

    await show(tester, BookmarkContentTab.event);
    expect(chips(tester), ['세미나']);
    expectOn(true);
    await tester.tap(find.byTooltip('카테고리 필터 해제'));
    await tester.pumpAndSettle();
    expect(events.filter, const SearchFilter());
    expectOn(false);

    jobs.updateFilter(
      const JobFilter(
        careerFilters: {JobCareerFilter.graduate},
        workRegions: {WorkRegion.seoul},
      ),
    );
    await show(tester, BookmarkContentTab.job);
    // No headline says these here.
    expect(chips(tester), ['예비 간호사', '서울']);
    expectOn(true);
    semantics.dispose();
  });

  testWidgets('the shifts the job list is kept to hide no bookmark', (
    tester,
  ) async {
    const shifts = {ShiftTime.day, ShiftTime.evening};
    jobs.updateFilter(const JobFilter(shifts: shifts));
    await show(tester, BookmarkContentTab.job);
    expect(findText('별빛병원'), findsOneWidget);
    // It does not tell its shifts.
    expect(findText('숲속의원'), findsOneWidget);
    expect(find.byType(FilterSwitch), findsNothing);
    expect(chips(tester), isEmpty);

    // Nor is anything asked for again once others are picked there.
    final asked = server.jobRequests;
    jobs.updateFilter(const JobFilter(shifts: {ShiftTime.night}));
    await tester.pumpAndSettle();
    expect(server.jobRequests, asked);
    jobs.updateFilter(
      const JobFilter(shifts: shifts, workRegions: {WorkRegion.jeju}),
    );
    await tester.pumpAndSettle();
    expect(server.jobRequests, asked + 1);

    // What is let go of here are the conditions that show here.
    await tester.tap(find.text('조건 모두 지우기'));
    await tester.pumpAndSettle();
    expect(jobs.filter, const JobFilter(shifts: shifts));
    expect(findText('숲속의원'), findsOneWidget);
  });

  testWidgets('conditions that leave none are let go of in one tap', (
    tester,
  ) async {
    await show(tester, BookmarkContentTab.event);
    await tester.tap(find.text('마감 제외'));
    await tester.pumpAndSettle();
    expect(find.text('간호 리더십 세미나'), findsNothing);
    expect(findText('조건에 맞는 북마크가 없어요'), findsOneWidget);
    await tester.tap(find.text('조건 모두 지우기'));
    await tester.pumpAndSettle();
    expect(events.filter, const SearchFilter());
    expect(find.text('간호 리더십 세미나'), findsOneWidget);

    jobs.updateFilter(const JobFilter(workRegions: {WorkRegion.jeju}));
    await show(tester, BookmarkContentTab.job);
    expect(findTextContaining('북마크한 채용공고를 모두'), findsOneWidget);
    await tester.tap(find.text('조건 모두 지우기'));
    await tester.pumpAndSettle();
    expect(jobs.filter, const JobFilter());
    expect(findText('별빛병원'), findsOneWidget);
  });

  for (final (tab, title, found) in const [
    (BookmarkContentTab.event, '북마크한 행사를 불러오지 못했어요', '간호 리더십 세미나'),
    (BookmarkContentTab.job, '북마크한 채용공고를 불러오지 못했어요', '별빛병원'),
  ]) {
    testWidgets('says that ${tab.name}s could not be loaded', (tester) async {
      server.isDown = true;
      await show(tester, tab);
      // A debug build tells of each attempt in a snack bar, one by one.
      while (Get.isSnackbarOpen) {
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      }
      expect(findText(title), findsOneWidget);
      server.isDown = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(findText(title), findsNothing);
      expect(findText(found), findsOneWidget);
    });
  }

  testWidgets('has room on a small phone with the largest text', (
    tester,
  ) async {
    events.updateFilter(
      SearchFilter(
        typeCodes: {EventType.SEMINAR.name},
        eventDateFrom: DateTime(2026, 11),
        eventDateTo: DateTime(2027, 1, 5),
      ),
    );
    jobs.updateFilter(
      const JobFilter(
        careerFilters: {JobCareerFilter.graduate},
        workRegions: {WorkRegion.seoul, WorkRegion.jeju},
        employmentTypes: {JobEmploymentType.fullTime},
      ),
    );
    for (final tab in BookmarkContentTab.values) {
      await show(tester, tab, size: const Size(320, 3000), textScale: 3);
      expect(tester.takeException(), isNull, reason: tab.name);
    }
  });
}
