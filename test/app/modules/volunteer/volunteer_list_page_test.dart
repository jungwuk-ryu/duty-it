import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/modules/home/cache/home_view_cache.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/views/home_view.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/volunteer/bindings/volunteer_filter_binding.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/modules/volunteer/views/volunteer_filter_view.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_day_strip.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/volunteer_program_tile.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/fake_volunteer_server.dart';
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

class _Main extends MainViewController {
  @override
  // ignore: must_call_super
  void onReady() {}
}

/// Has no events, which the other list on the tab is of.
class _Server extends FakeVolunteerServer {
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
  }) async => RequestSuccess(
    const EventsResponse(
      events: [],
      pageInfo: EventsPageInfo(hasNext: false, nextCursor: null, pageSize: 1),
    ),
  );
}

/// Without the search bar's text, around which the whole bar takes a tap.
class _TapTargets extends MinimumTapTargetGuideline {
  const _TapTargets() : super(size: const Size.square(44), link: '');

  @override
  bool shouldSkipNode(SemanticsNode node) =>
      node.flagsCollection.isTextField || super.shouldSkipNode(node);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Server server;
  late VolunteerFilterService filters;

  setUpAll(() async {
    await LocalBox.init(SearchFilterService.storageBoxName);
    await LocalBox.init(HomeViewCache.boxName);
    await LocalBox.init(VolunteerFilterService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    Get.testMode = true;
    // Noon in Korea, on a Sunday.
    VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 3);
    await LocalBox(VolunteerFilterService.storageBoxName).erase();
    Get.put<AppSettingsService>(FakeAppSettings()).homeFeed.value = 'volunteer';
    Get.put<AuthService>(_Auth());
    Get.put(SearchFilterService());
    filters = Get.put(VolunteerFilterService());
    server = Get.put<ApiClient>(_Server()) as _Server;
    Get.put<MainViewController>(_Main());
  });
  tearDown(() {
    VolunteerListing.clock = DateTime.now;
    // A reset alone leaves it listening for the app to come back.
    Get.delete<VolunteerFeedController>();
    Get.reset();
  });

  /// Opens the list, which loads what the server has by then.
  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(390, 2400),
    double textScale = 1,
    bool isDark = false,
  }) async {
    final auth = FakeFirebaseAuth();
    Get.put(VolunteerFeedController(auth: auth, analytics: _Analytics()));
    Get.put(HomeViewController(analytics: _Analytics(), auth: auth))
            .loadEventListFromCache =
        false;
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: isDark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          // As in main.dart, with an overlay above the navigator.
          child: DuoLayout(
            child: Overlay(
              initialEntries: [OverlayEntry(builder: (_) => child!)],
            ),
          ),
        ),
        home: const Scaffold(body: HomeView()),
        getPages: [
          GetPage(
            name: Routes.VOLUNTEER_FILTER,
            page: () => const VolunteerFilterView(),
            binding: VolunteerFilterBinding(),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The programs of the list, from the top.
  List<int> listed(WidgetTester tester) => [
    for (final tile in tester.widgetList<VolunteerProgramTile>(
      find.byType(VolunteerProgramTile),
    ))
      tile.program.id,
  ];

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// What the chips say the list is kept to.
  List<String> chips(WidgetTester tester) => [
    for (final chip in tester.widgetList<Chip>(find.byType(Chip)))
      (chip.label as Text).data!,
  ];

  /// A line below may say the same of when its program runs.
  Finder switchOf(String label) => find.widgetWithText(CategoryTag, label);

  Future<void> search(WidgetTester tester, String words) async {
    await tester.enterText(find.byType(TextField), words);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  const weekend = {Weekday.saturday, Weekday.sunday};
  final saturday = DateTime.utc(2027, 1, 2);

  group('the days above the list', () {
    testWidgets('keep to those the person is free', (tester) async {
      server.programs = [
        volunteerProgram(1),
        volunteerProgram(2, weekdays: weekend),
        volunteerProgram(3, weekdays: {Weekday.monday}),
        volunteerProgram(4),
      ];
      await show(tester);
      expect(findText('언제 시간이 되나요?'), findsOneWidget);
      expect(listed(tester), [1, 2, 3, 4]);

      await tap(tester, find.bySemanticsLabel('1월 2일 토요일'));
      expect(findText('1월 2일 토요일에 활동하는 봉사'), findsOneWidget);
      expect(filters.filter.freeTime.days, {saturday});
      // The ones nobody can tell it of come after, and are said to be so.
      expect(listed(tester), [2, 1, 4]);
      final unsure = tester.getTopLeft(find.text('요일을 확인해야 하는 봉사')).dy;
      final tiles = find.byType(VolunteerProgramTile);
      expect(tester.getTopLeft(tiles.at(0)).dy, lessThan(unsure));
      expect(tester.getTopLeft(tiles.at(1)).dy, greaterThan(unsure));
      expect(findTextContaining('활동 요일을 확실히 알 수 없는'), findsOneWidget);
      expect(findTextContaining('하루만 참여할 수 있는지는'), findsOneWidget);

      await tap(tester, find.text('선택 해제'));
      expect(filters.filter, const VolunteerFilter());
      expect(listed(tester), [1, 2, 3, 4]);
    });

    testWidgets('are let go by a button that is there only then', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      server.programs = [volunteerProgram(1)];
      await show(tester);
      final clear = find.text('선택 해제');
      expect(clear.hitTestable(), findsNothing);
      expect(find.semantics.byLabel('선택 해제'), findsNothing);
      final day = find.bySemanticsLabel('12월 28일 월요일');
      final place = tester.getRect(day);

      await tap(tester, switchOf('저녁'));
      expect(clear.hitTestable(), findsOneWidget);
      expect(find.semantics.byLabel('선택 해제'), findsOne);
      expect(tester.getRect(day), place, reason: 'under the finger');
      // All of them together ask for nothing, but still are there to let go.
      await tap(tester, switchOf('오전'));
      await tap(tester, switchOf('오후'));
      expect(findText('언제 시간이 되나요?'), findsOneWidget);
      expect(clear.hitTestable(), findsOneWidget);
      await tap(tester, clear);
      expect(clear.hitTestable(), findsNothing);
      semantics.dispose();
    });

    testWidgets('have the weekend and the parts of the day in one tap', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      server.programs = [
        volunteerProgram(
          1,
          weekdays: weekend,
          timeSlots: {VolunteerTimeSlot.afternoon},
        ),
        volunteerProgram(2, weekdays: weekend),
        volunteerProgram(
          3,
          weekdays: weekend,
          timeSlots: {VolunteerTimeSlot.morning},
        ),
      ];
      await show(tester);
      bool? isOn(String label) => tester
          .getSemantics(find.bySemanticsLabel('$label에 활동하는 봉사만'))
          .flagsCollection
          .isToggled
          .toBoolOrNull();
      expect(isOn('주말'), isFalse);

      await tap(tester, switchOf('주말'));
      await tap(tester, switchOf('오후'));
      expect(isOn('주말'), isTrue);
      expect(isOn('오후'), isTrue);
      expect(findText('주말 오후에 활동하는 봉사'), findsOneWidget);
      expect(find.text('요일·시간을 확인해야 하는 봉사'), findsOneWidget);
      expect(listed(tester), [1, 2]);

      await tap(tester, switchOf('주말'));
      expect(isOn('주말'), isFalse);
      expect(filters.filter.freeTime.timeSlots, {VolunteerTimeSlot.afternoon});

      // Every day is any day, and the weekend is among them.
      filters.updateFilter(
        const VolunteerFilter(
          freeTime: VolunteerFreeTime(weekdays: {...Weekday.values}),
        ),
      );
      await tester.pumpAndSettle();
      expect(isOn('주말'), isTrue);
      await tap(tester, switchOf('주말'));
      expect(isOn('주말'), isFalse);
      expect(filters.filter.freeTime.weekdays.any(weekend.contains), isFalse);
      semantics.dispose();
    });

    testWidgets('go on from the next day at midnight', (tester) async {
      filters.updateFilter(
        VolunteerFilter(
          freeTime: VolunteerFreeTime(
            days: {DateTime.utc(2026, 12, 27), saturday},
          ),
        ),
      );
      server.programs = [volunteerProgram(1)];
      await show(tester);
      final asked = server.calls.length;

      // Left open, from noon to a moment past midnight in Korea.
      VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 15, 0, 1);
      await tester.pump(const Duration(hours: 12, seconds: 1));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('12월 28일 월요일, 오늘'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^12월 27일')), findsNothing);
      expect(filters.filter.freeTime.days, {saturday});
      expect(server.calls.length, greaterThan(asked));
    });

    testWidgets('say what a holiday can mean', (tester) async {
      server.programs = [
        volunteerProgram(1, weekdays: {Weekday.friday, Weekday.saturday}),
      ];
      await show(tester);
      await tap(tester, find.bySemanticsLabel('1월 1일 금요일, 공휴일'));
      expect(findTextContaining('1월 1일은 공휴일이라 쉬는 곳이 많아요'), findsOneWidget);
    });

    testWidgets('show those picked elsewhere', (tester) async {
      void pick(DateTime day) => filters.updateFilter(
        VolunteerFilter(freeTime: VolunteerFreeTime(days: {day})),
      );
      final today = find.bySemanticsLabel('12월 27일 일요일, 오늘').hitTestable();
      final later = find.bySemanticsLabel('1월 20일 수요일').hitTestable();
      pick(DateTime.utc(2027, 1, 20));
      await show(tester);
      expect(later, findsOneWidget);
      expect(today, findsNothing);

      // On the filter page, while this one is under it.
      pick(DateTime.utc(2026, 12, 27));
      await tester.pumpAndSettle();
      expect(today, findsOneWidget);
      expect(later, findsNothing);

      // With none left they start at today again, as when opened.
      pick(DateTime.utc(2027, 1, 20));
      await tester.pumpAndSettle();
      expect(today, findsNothing);
      filters.resetFilter();
      await tester.pumpAndSettle();
      expect(today, findsOneWidget);
    });

    testWidgets('stay where they were moved to by hand', (tester) async {
      server.programs = [volunteerProgram(1)];
      await show(tester);
      final today = find.bySemanticsLabel('12월 27일 일요일, 오늘').hitTestable();
      final later = find.bySemanticsLabel('1월 6일 수요일').hitTestable();
      await tester.drag(find.byType(VolunteerDayStrip), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(today, findsNothing);
      final place = tester.getRect(later);

      await tap(tester, later);
      expect(filters.filter.freeTime.days, {DateTime.utc(2027, 1, 6)});
      await tap(tester, switchOf('저녁'));
      await tap(tester, find.text('선택 해제'));
      expect(filters.filter, const VolunteerFilter());
      expect(tester.getRect(later), place);
    });
  });

  testWidgets('the filter button is on for what chips below the days say', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    server.programs = [volunteerProgram(1)];
    await show(tester);
    for (final (filter, label) in [
      (const VolunteerFilter(), null),
      (
        VolunteerFilter(
          freeTime: VolunteerFreeTime(
            days: {saturday},
            timeSlots: const {VolunteerTimeSlot.morning},
          ),
        ),
        null,
      ),
      (
        const VolunteerFilter(eligibility: VolunteerEligibility.nurse),
        '간호사 참여 가능',
      ),
      (const VolunteerFilter(regions: {WorkRegion.jeju}), '제주'),
      (const VolunteerFilter(categories: {VolunteerCategory.care}), '돌봄'),
      (VolunteerFilter(categories: VolunteerCategory.values.toSet()), '모든 분야'),
      (const VolunteerFilter(online: true), '비대면'),
      (const VolunteerFilter(online: false), '대면'),
      (const VolunteerFilter(includeUpcoming: false), '모집 중만'),
    ]) {
      filters.updateFilter(filter);
      await tester.pumpAndSettle();
      expect(chips(tester), [?label]);
      expect(
        tester.getSemantics(find.byTooltip('필터')),
        isSemantics(isSelected: label != null),
        reason: '${filter.toJson()}',
      );
    }
    semantics.dispose();
  });

  testWidgets('conditions are let go of one by one, but for the days', (
    tester,
  ) async {
    final free = VolunteerFreeTime(days: {saturday});
    filters.updateFilter(
      VolunteerFilter(
        eligibility: VolunteerEligibility.nursingStudent,
        regions: const {WorkRegion.seoul},
        categories: const {VolunteerCategory.care},
        online: true,
        includeUpcoming: false,
        freeTime: free,
      ),
    );
    await show(tester);
    final left = chips(tester);
    expect(left, hasLength(5));
    for (final name in ['지역', '모집 상태', '참여 대상', '활동 방식', '분야']) {
      left.remove(
        tester
            .widget<Text>(
              find.descendant(
                of: find.ancestor(
                  of: find.byTooltip('$name 필터 해제'),
                  matching: find.byType(Chip),
                ),
                matching: find.byType(Text),
              ),
            )
            .data,
      );
      await tap(tester, find.byTooltip('$name 필터 해제'));
      expect(chips(tester), left);
    }
    expect(filters.filter, VolunteerFilter(freeTime: free));
  });

  testWidgets('has the search and the filter where the other tab has them', (
    tester,
  ) async {
    await show(tester);
    final search = tester.getRect(find.byType(HomeSearchBar));
    final filter = tester.getRect(find.byTooltip('필터'));
    await tap(tester, find.text('행사'));
    expect(find.byType(VolunteerDayStrip), findsNothing);
    expect(tester.getRect(find.byType(HomeSearchBar)), search);
    expect(tester.getRect(find.byTooltip('필터')), filter);
  });

  group('the list', () {
    testWidgets('is read from the top, a header before its lines', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      server.programs = [
        volunteerProgram(1, closes: DateTime.utc(2026, 12, 27)),
        volunteerProgram(2, closes: DateTime.utc(2026, 12, 30)),
      ];
      await show(tester);
      final read = [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      int placeOf(String words) =>
          read.indexWhere((label) => label.contains(words));
      final order = [
        for (final words in ['오늘 마감', '봉사자 모집 1', '일주일 안에 마감', '봉사자 모집 2'])
          placeOf(words),
      ];
      expect(order.first, isNonNegative);
      expect(order, [...order]..sort());
      semantics.dispose();
    });

    testWidgets('tells of none that fits only while there is none', (
      tester,
    ) async {
      server
        ..programs = [
          for (var id = 1; id <= 10; id++) volunteerProgram(id),
          // The server has its date, but not the day of the week that it is.
          volunteerProgram(11, start: saturday, end: saturday),
        ]
        ..pageSize = 10;
      filters.updateFilter(
        VolunteerFilter(freeTime: VolunteerFreeTime(days: {saturday})),
      );
      await show(tester);
      expect(listed(tester), contains(11));
      expect(find.text('요일이 확인된 봉사는 없어요'), findsNothing);
      expect(find.text('요일을 확인해야 하는 봉사'), findsOneWidget);
    });

    testWidgets('is told by how soon each closes', (tester) async {
      final semantics = tester.ensureSemantics();
      server.programs = [
        volunteerProgram(1, closes: DateTime.utc(2026, 12, 27)),
        volunteerProgram(2, closes: DateTime.utc(2026, 12, 30)),
        volunteerProgram(3, closes: DateTime.utc(2026, 12, 31)),
        volunteerProgram(4, closes: DateTime.utc(2027, 2, 1)),
      ];
      await show(tester);
      for (final group in ['오늘 마감', '일주일 안에 마감', '그 뒤에 마감']) {
        expect(find.text(group), findsOneWidget, reason: group);
        // Read out on its own, and not as a part of the line below it.
        expect(find.semantics.byLabel(group), findsOne, reason: group);
      }
      semantics.dispose();
    });

    testWidgets('side by side has a word above it in place of headers', (
      tester,
    ) async {
      server.programs = [
        volunteerProgram(1, weekdays: weekend),
        volunteerProgram(2, weekdays: weekend),
        volunteerProgram(3),
      ];
      await show(tester, size: const Size(1024, 1200), isDark: true);
      await tap(tester, find.bySemanticsLabel('1월 2일 토요일'));
      expect(tester.takeException(), isNull);
      expect(find.text('요일을 확인해야 하는 봉사'), findsNothing);
      expect(findTextContaining('요일을 알 수 없는 봉사는 뒤에 모아 뒀어요'), findsOneWidget);
    });

    for (final width in [390.0, 1024.0]) {
      testWidgets('credits AI only where it wrote a line, $width wide', (
        tester,
      ) async {
        final note = findText('한 줄 소개는 AI가 정리했어요');
        server.programs = [volunteerProgram(1), volunteerProgram(2)];
        await show(tester, size: Size(width, 1600));
        expect(listed(tester), [1, 2]);
        expect(note, findsNothing);

        server.programs = [
          volunteerProgram(1),
          volunteerProgram(2, summary: '환자 안내를 도와요'),
        ];
        filters.updateFilter(const VolunteerFilter(includeUpcoming: false));
        await tester.pumpAndSettle();
        expect(findText('환자 안내를 도와요'), findsOneWidget);
        expect(note, findsOneWidget);
      });
    }

    testWidgets('has a way out when nothing runs then', (tester) async {
      server.programs = [
        volunteerProgram(1, weekdays: {Weekday.monday}),
      ];
      await show(tester);
      await tap(tester, switchOf('주말'));
      expect(findText('그때 활동하는 봉사가 없어요'), findsOneWidget);
      await tap(tester, find.text('날짜·시간 조건 빼기'));
      expect(listed(tester), [1]);
    });

    testWidgets('finds a word past the conditions in one tap', (tester) async {
      server.programs = [
        volunteerProgram(1),
        volunteerProgram(
          2,
          title: '말벗 봉사',
          summary: '어르신과 이야기를 나눠요',
          region: WorkRegion.jeju,
          category: VolunteerCategory.care,
        ),
      ];
      await show(tester);
      await search(tester, '말벗');
      expect(findText('‘말벗’ 검색 결과'), findsOneWidget);
      expect(findText('찾는 봉사가 없어요'), findsOneWidget);
      await tap(tester, find.text('모든 봉사에서 찾기'));
      expect(listed(tester), [2]);
      // With the words that were searched for in sight.
      expect(findText('말벗 봉사'), findsOneWidget);
      expect(findText('어르신과 이야기를 나눠요'), findsNothing);
      expect(find.text('한 줄 소개는 AI가 정리했어요'), findsNothing);
    });

    testWidgets('ends with the kind it leaves out', (tester) async {
      server.programs = [
        volunteerProgram(1),
        volunteerProgram(2, category: VolunteerCategory.care),
      ];
      await show(tester);
      expect(listed(tester), [1]);
      await tap(tester, find.text('돌봄 봉사도 보기'));
      expect(listed(tester), [1, 2]);
      expect(find.text('돌봄 봉사도 보기'), findsNothing);
    });
  });

  testWidgets('the filter page counts what the list then shows', (
    tester,
  ) async {
    const jeju = WorkRegion.jeju;
    server.programs = [
      volunteerProgram(1, title: '헌혈 캠페인', weekdays: weekend),
      volunteerProgram(2, title: '헌혈 안내', region: jeju, weekdays: weekend),
      volunteerProgram(3, region: jeju, weekdays: weekend),
      volunteerProgram(4, region: jeju, weekdays: weekend),
      for (var id = 5; id <= 7; id++)
        volunteerProgram(
          id,
          title: '헌혈 안내',
          region: jeju,
          weekdays: {Weekday.monday},
        ),
    ];
    await show(tester);
    await search(tester, '헌혈');
    await tap(tester, find.byTooltip('필터'));
    await tap(tester, find.text('제주').last);
    expect(findText('봉사 4개 보기'), findsOneWidget);
    await tap(tester, find.bySemanticsLabel('매주 토요일'));
    expect(findText('봉사 1개 보기'), findsOneWidget);
    await tap(tester, find.byType(AppNormalButton));
    expect(listed(tester), [2]);
  });

  for (final width in [390.0, 360.0]) {
    testWidgets('everything is large enough to tap on a phone $width wide', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      server.programs = [volunteerProgram(1), volunteerProgram(2)];
      await show(tester, size: Size(width, 2400));
      await tap(tester, switchOf('주말'));
      await expectLater(tester, meetsGuideline(const _TapTargets()));
      semantics.dispose();
    });
  }

  testWidgets('has room on a small phone with the largest text', (
    tester,
  ) async {
    filters.updateFilter(
      VolunteerFilter(
        freeTime: VolunteerFreeTime(
          days: {saturday, DateTime.utc(2027, 1, 3)},
          timeSlots: const {VolunteerTimeSlot.morning},
        ),
      ),
    );
    server.programs = [
      volunteerProgram(
        1,
        weekdays: weekend,
        timeSlots: {VolunteerTimeSlot.morning},
      ),
      volunteerProgram(2),
    ];
    await show(tester, size: const Size(320, 4400), textScale: 3);
    expect(tester.takeException(), isNull);
    expect(listed(tester), [1, 2]);
  });
}
