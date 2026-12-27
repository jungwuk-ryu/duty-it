import 'dart:ui' show DisplayFeature, DisplayFeatureType, DisplayFeatureState;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/search_filter/bindings/search_filter_binding.dart';
import 'package:duty_it/app/modules/search_filter/controllers/search_filter_view_controller.dart';
import 'package:duty_it/app/modules/search_filter/views/search_filter_view.dart';
import 'package:duty_it/app/modules/search_filter/widgets/date_range_filter_fields.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/search_filter/event_list_scope.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_event_server.dart';
import '../../../helpers/shown_text.dart';

class _Filters extends SearchFilterService {
  @override
  // Nothing a test picks is stored.
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  late SearchFilterService filters;
  late FakeEventServer server;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    filters = Get.put<SearchFilterService>(_Filters());
    server = Get.put<ApiClient>(FakeEventServer()) as FakeEventServer;
  });
  tearDown(Get.reset);

  const moonlight = Host(id: 2, name: '달빛병원');

  /// Opens the filter page with a list behind it.
  Future<SearchFilterViewController> open(
    WidgetTester tester, {
    EventListScope list = const EventListScope(),
    Size size = const Size(390, 2400),
    double textScale = 1,
    bool isDark = false,
    Rect? hinge,
    double sideBar = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: isDark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: EdgeInsets.only(right: sideBar),
            viewPadding: EdgeInsets.only(right: sideBar),
            displayFeatures: [
              if (hinge != null)
                DisplayFeature(
                  bounds: hinge,
                  type: DisplayFeatureType.hinge,
                  state: DisplayFeatureState.postureHalfOpened,
                ),
            ],
          ),
          child: DuoLayoutScope(
            data: DuoLayoutData(
              isDuo: sideBar > 0,
              verticalBarEdge: sideBar > 0 ? 'right' : null,
              divisions: [?hinge],
            ),
            child: child!,
          ),
        ),
        home: Scaffold(
          body: TextButton(
            onPressed: () => Get.to(() => const SearchFilterView()),
            child: const Text('목록'),
          ),
        ),
      ),
    );
    final controller = Get.put(
      SearchFilterViewController(list: list, now: () => server.now),
    );
    await tester.tap(find.text('목록'));
    await tester.pumpAndSettle();
    return controller;
  }

  /// Waits until what was picked is counted, which nothing on the page moves
  /// for.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(findText(label).last);
    await settle(tester);
  }

  Future<void> apply(WidgetTester tester) async {
    await tester.tap(find.byType(AppNormalButton));
    await tester.pumpAndSettle();
  }

  bool canReset(WidgetTester tester) => tester
      .widget<TextButton>(
        find.ancestor(of: find.text('초기화'), matching: find.byType(TextButton)),
      )
      .enabled;

  testWidgets('with nothing set it says what the list has, without a number', (
    tester,
  ) async {
    await open(tester);
    expect(findText('모든 행사'), findsOneWidget);
    expect(findText('행사 보기'), findsOneWidget);
    expect(canReset(tester), isFalse);
    expect(server.calls, isEmpty);
  });

  testWidgets('what is picked makes a sentence and a number', (tester) async {
    server.events = [
      event(1),
      event(2, start: '2027-03-01T10:00:00', type: 'WEBINAR'),
      event(3, start: '2027-03-02T10:00:00', type: 'WORKSHOP'),
      event(4, start: '2027-04-01T10:00:00'),
      event(5, start: null, type: 'SUPPORTERS'),
    ];
    final controller = await open(tester);

    await tap(tester, '1월');
    expect(findText('1월에 열리는 모든 행사'), findsOneWidget);
    expect(findText('행사 1개 보기'), findsOneWidget);
    expect(findText('행사 날짜가 따로 없는 서포터즈·공모전 등은 빠져요'), findsOneWidget);

    await tap(tester, '3월');
    expect(findText('1월~3월에 열리는 모든 행사'), findsOneWidget);
    expect(findText('행사 3개 보기'), findsOneWidget);

    await tap(tester, '세미나');
    await tap(tester, '웨비나');
    expect(findText('1월~3월에 열리는 세미나·웨비나 행사'), findsOneWidget);
    expect(findText('세미나·웨비나 행사를 볼게요'), findsOneWidget);
    expect(findText('행사 2개 보기'), findsOneWidget);
    expect(canReset(tester), isTrue);

    expect(filters.filter, const SearchFilter(), reason: 'not applied yet');
    await apply(tester);
    expect(find.byType(SearchFilterView), findsNothing);
    expect(
      filters.filter,
      SearchFilter(
        eventDateFrom: DateTime(2027),
        eventDateTo: DateTime(2027, 3, 31),
        typeCodes: const {'SEMINAR', 'WEBINAR'},
      ),
    );
    expect(controller.draft, filters.filter);
  });

  testWidgets('the months are the first and the last day below them', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = await open(tester);
    List<String> pickedMonths() => [
      for (final month in controller.months)
        if (tester
                .getSemantics(
                  find.bySemanticsLabel('${month.year}년 ${month.month}월'),
                )
                .flagsCollection
                .isSelected
                .toBoolOrNull() ??
            false)
          '${month.month}월',
    ];
    String dayAt(String edge) =>
        tester.getSemantics(find.bySemanticsLabel('행사 기간 $edge')).value;

    expect(controller.months.map((month) => month.month), [12, 1, 2, 3, 4, 5]);
    expect((dayAt('시작일'), dayAt('종료일')), ('제한 없음', '제한 없음'));

    await tap(tester, '4월');
    await tap(tester, '2월');
    expect(pickedMonths(), ['2월', '3월', '4월']);
    expect((dayAt('시작일'), dayAt('종료일')), ('2027.02.01', '2027.04.30'));

    // Without its first day it goes on from any day until the last.
    await tester.tap(find.byTooltip('행사 기간 시작일 지우기'));
    await settle(tester);
    expect(pickedMonths(), ['12월', '1월', '2월', '3월', '4월']);
    expect(findText('4월 30일까지 열리는 모든 행사'), findsOneWidget);

    // A month that it has only some days of is not filled in.
    controller.eventDateFrom = DateTime(2027, 2, 10);
    await settle(tester);
    expect(pickedMonths(), ['3월', '4월']);
    expect(findText('2월 10일~4월 30일에 열리는 모든 행사'), findsOneWidget);

    await tester.tap(find.text('초기화'));
    await settle(tester);
    expect(pickedMonths(), isEmpty);
    expect(findText('모든 행사'), findsOneWidget);
    expect(canReset(tester), isFalse);
    semantics.dispose();
  });

  testWidgets('a page left open into the next month goes on from it', (
    tester,
  ) async {
    final controller = await open(tester);
    server.now = DateTime.utc(2027, 1, 1, 3);
    await tap(tester, '12월');
    expect(controller.draft, const SearchFilter(), reason: 'it is over');
    expect(find.text('12월'), findsNothing);
    expect(find.text('6월'), findsOneWidget);
  });

  testWidgets('what closed is left out, and what ended with it', (
    tester,
  ) async {
    server.events = [
      event(1),
      event(2, closes: '2026-12-27'),
      event(3, start: '2026-12-01T10:00:00'),
    ];
    final controller = await open(tester);
    await tap(tester, '마감 제외');
    expect(findText('마감되지 않은 모든 행사'), findsOneWidget);
    expect(findText('행사 1개 보기'), findsOneWidget);
    expect(
      findText('모집이 끝난 행사는 빼고 보여드려요. 마감일을 알 수 없는 행사는 시작하기 전까지 나와요'),
      findsOneWidget,
    );
    expect(findText('마감 제외를 고르면 종료된 행사도 함께 빠져요'), findsOneWidget);
    expect(controller.draft.includeFinished, isFalse);

    // Asking for those that ended takes the ones that closed back in.
    await tap(tester, '보기');
    expect(controller.draft, const SearchFilter());
    expect(findText('아직 끝나지 않은 행사 뒤에 이어서 보여드려요'), findsOneWidget);

    await tap(tester, '안 보기');
    expect(findText('종료되지 않은 모든 행사'), findsOneWidget);
    expect(findText('행사 2개 보기'), findsOneWidget);

    // It is kept for when the ones that closed come back.
    await tap(tester, '마감 제외');
    await tap(tester, '전체');
    expect(controller.draft, const SearchFilter(showEnded: false));
  });

  testWidgets('a period for applications counts once it has a day', (
    tester,
  ) async {
    server.events = [
      event(1, opens: '2027-01-02', closes: '2027-01-05'),
      event(2, opens: '2027-01-04', closes: '2027-01-08'),
    ];
    final controller = await open(tester);
    await tap(tester, '기간 지정');
    expect(find.byType(DateRangeFilterFields), findsNWidgets(2));
    expect(findText('시작일과 종료일 중 하나만 골라도 돼요'), findsOneWidget);
    expect(findText('모든 행사'), findsOneWidget);
    expect(findText('행사 보기'), findsOneWidget);
    expect(canReset(tester), isTrue);

    controller.recruitmentDateTo = DateTime(2027, 1, 3);
    await settle(tester);
    expect(findText('1월 3일까지 모집을 시작하는 모든 행사'), findsOneWidget);
    expect(findText('이 기간에 하루라도 모집하는 행사를 보여드려요'), findsOneWidget);
    expect(findText('행사 1개 보기'), findsOneWidget);

    controller.recruitmentDateFrom = DateTime(2027, 1, 3);
    await settle(tester);
    expect(findText('1월 3일에 모집하는 모든 행사'), findsOneWidget);

    controller.recruitmentDateTo = null;
    await settle(tester);
    expect(findText('1월 3일 이후 마감하는 모든 행사'), findsOneWidget);
    expect(findText('행사 2개 보기'), findsOneWidget);

    // Its days are left behind along with it.
    await tap(tester, '마감 제외');
    await apply(tester);
    expect(
      filters.filter,
      const SearchFilter(recruitment: RecruitmentFilter.withoutClosed),
    );
  });

  testWidgets('a period for applications without a day is none', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, '기간 지정');
    await apply(tester);
    expect(filters.filter, const SearchFilter());
  });

  testWidgets('a host is picked from the list of them', (tester) async {
    server.events = [event(1), event(2, host: moonlight)];
    final controller = await open(tester);
    await tap(tester, '주최 기관 고르기');
    await tap(tester, '달빛병원');
    expect(find.byType(BottomSheet), findsNothing);
    expect(findText('달빛병원'), findsOneWidget);
    expect(findText('주최 기관 고르기'), findsNothing);
    expect(findText('달빛병원 주최 행사'), findsOneWidget);
    expect(findText('행사 1개 보기'), findsOneWidget);

    await tap(tester, '세미나');
    expect(findText('달빛병원 주최 세미나 행사'), findsOneWidget);
    await tap(tester, '세미나');

    // Another one takes its place.
    await tap(tester, '달빛병원');
    await tap(tester, '별빛학회');
    expect(findText('별빛학회 주최 행사'), findsOneWidget);

    await tester.tap(find.byTooltip('주최 지우기'));
    await settle(tester);
    expect(controller.draft, const SearchFilter());
    expect(findText('주최 기관 고르기'), findsOneWidget);
  });

  testWidgets('nothing left names the condition to take out', (tester) async {
    server.events = [
      for (var id = 1; id <= 7; id++) event(id, host: moonlight),
      event(8, start: '2027-02-01T10:00:00'),
    ];
    final controller = await open(tester);
    await tap(tester, '3월');
    expect(findText('지금은 맞는 행사가 없어요'), findsOneWidget);
    expect(findText('이 조건으로 보기'), findsOneWidget);
    await tester.tap(find.textContaining('행사 기간 조건을 빼면 8개'));
    await settle(tester);
    expect(controller.draft, const SearchFilter());
    expect(findText('지금은 맞는 행사가 없어요'), findsNothing);

    controller.selectHost(moonlight);
    await tap(tester, '2월');
    await tester.tap(find.textContaining('행사 기간 조건을 빼면 7개'));
    await settle(tester);
    expect(findText('행사 7개 보기'), findsOneWidget);

    await tap(tester, '웨비나');
    expect(find.textContaining('카테고리 조건을 빼면 7개'), findsOneWidget);
    await tap(tester, '웨비나');

    await tap(tester, '기간 지정');
    controller.recruitmentDateFrom = DateTime(2027, 5);
    await settle(tester);
    await tester.tap(find.textContaining('모집 기간 조건을 빼면 7개'));
    await settle(tester);
    expect(controller.draft, const SearchFilter(host: moonlight));
  });

  testWidgets('only those that ended are no match', (tester) async {
    server.events = [
      event(1, start: '2026-12-01T10:00:00'),
      event(2, start: '2026-12-27T10:00:00'),
      event(3),
    ];
    final controller = await open(tester);
    controller.eventDateTo = DateTime(2026, 12, 27);
    await settle(tester);
    expect(findText('12월 27일까지 열리는 모든 행사'), findsOneWidget);
    expect(findText('지금은 종료된 행사만 2개 있어요'), findsOneWidget);
    expect(find.textContaining('행사 기간 조건을 빼면 1개'), findsOneWidget);
    expect(findText('이 조건으로 보기'), findsOneWidget);

    await tap(tester, '안 보기');
    expect(findText('지금은 맞는 행사가 없어요'), findsOneWidget);
  });

  testWidgets('counts within the list it was opened from', (tester) async {
    server.events = [
      event(1, title: '통증 간호', isBookmarked: true),
      event(2, title: '통증 관리'),
      event(3, isBookmarked: true),
    ];
    await tester.pumpWidget(
      GetMaterialApp(
        home: const SizedBox(),
        getPages: [
          GetPage(
            name: '/filter',
            page: () => const SearchFilterView(),
            binding: SearchFilterBinding(),
          ),
        ],
      ),
    );
    Get.toNamed(
      '/filter',
      arguments: const EventListScope(searchKeyword: '통증', isBookmarks: true),
    );
    await settle(tester);
    // Another page on top has arguments of its own.
    final controller = Get.find<SearchFilterViewController>();
    controller.toggleType('SEMINAR');
    await settle(tester);
    expect(findText('북마크한 행사 1개 보기'), findsOneWidget);
    expect(server.calls.single.isBookmarks, isTrue);
  });

  testWidgets('among bookmarks, nothing left is said of them alone', (
    tester,
  ) async {
    server.events = [
      event(1, start: '2026-12-27T10:00:00', isBookmarked: true),
      event(2, start: '2027-01-10T10:00:00'),
    ];
    final controller = await open(
      tester,
      list: const EventListScope(isBookmarks: true),
    );
    expect(findText('북마크한 행사 보기'), findsOneWidget);
    await tap(tester, '1월');
    expect(findText('북마크 중에는 맞는 행사가 없어요'), findsOneWidget);

    controller.eventDateFrom = DateTime(2026, 12);
    await settle(tester);
    expect(findText('북마크 중에는 종료된 행사만 1개 있어요'), findsOneWidget);
  });

  testWidgets('has no number while the server is out of reach', (tester) async {
    server
      ..events = [event(1)]
      ..isUp = (_) => false;
    await open(tester);
    await tap(tester, '1월');
    expect(tester.takeException(), isNull);
    expect(findText('이 조건으로 보기'), findsOneWidget);
    expect(findText('지금은 맞는 행사가 없어요'), findsNothing);
  });

  testWidgets('leaving without applying changes nothing', (tester) async {
    const kept = SearchFilter(typeCodes: {'WEBINAR'});
    filters.updateFilter(kept);
    await open(tester);
    expect(findText('웨비나 행사'), findsOneWidget);
    await tap(tester, '웨비나');
    await tap(tester, '1월');
    await tester.tap(find.byTooltip('뒤로 가기'));
    await settle(tester);
    expect(find.byType(SearchFilterView), findsNothing);
    expect(filters.filter, kept);
  });

  testWidgets('the types are the server\'s, also while it is open', (
    tester,
  ) async {
    final types = EventTypeCatalogService.ensureRegistered();
    types.catalogRx.value = EventTypeCatalog.listed(const [
      EventTypeInfo(code: 'CONFERENCE', name: '컨퍼런스/학술대회', displayOrder: 10),
      EventTypeInfo(
        code: 'FAIR',
        name: '박람회',
        description: '취업·진로 박람회예요. 현장 면접도 있어요.',
        displayOrder: 20,
      ),
      EventTypeInfo(code: 'GATHERING', name: '모임', displayOrder: 30),
      EventTypeInfo(code: 'VOLUNTEER', name: '봉사활동', displayOrder: 40),
    ]);
    server.events = [event(1, type: 'FAIR'), event(2, type: 'WEBINAR')];
    final controller = await open(tester);
    expect(findText('취업·진로 박람회예요'), findsOneWidget);
    expect(find.text('모임'), findsOneWidget);
    expect(find.text('웨비나'), findsNothing);
    expect(find.text('봉사활동'), findsNothing, reason: 'it has its own list');

    await tap(tester, '박람회');
    expect(findText('박람회 행사'), findsOneWidget);
    expect(findText('행사 1개 보기'), findsOneWidget);

    // It no longer counts once it is gone.
    types.catalogRx.value = EventTypeCatalog.listed(const [
      EventTypeInfo(code: 'WEBINAR', name: '웨비나', displayOrder: 10),
    ]);
    await settle(tester);
    expect(find.text('박람회'), findsNothing);
    expect(find.text('웨비나'), findsOneWidget);
    expect(findText('모든 행사'), findsOneWidget);
    expect(controller.isAnySet, isFalse);
  });

  for (final (size, sideBar, hinge, textScale) in const [
    (Size(390, 844), 0.0, null, 1.0),
    (Size(360, 640), 0.0, null, 1.6),
    (Size(466, 678), 84.0, null, 1.0),
    (Size(1000, 700), 84.0, Rect.fromLTWH(480, 0, 24, 700), 1.0),
    (Size(1280, 800), 0.0, null, 1.0),
  ]) {
    for (final isDark in [false, true]) {
      testWidgets('a day is picked from a calendar, on $size '
          '(text $textScale, dark $isDark)', (tester) async {
        final controller = await open(
          tester,
          size: size,
          textScale: textScale,
          isDark: isDark,
          sideBar: sideBar,
          hinge: hinge,
        );
        final calendar = find.byType(DatePickerDialog);
        Future<void> tapInPage(Finder target) async {
          await tester.scrollUntilVisible(
            target,
            100,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(target);
          await settle(tester);
          await tester.tap(target);
          await settle(tester);
        }

        Future<void> show(String field) async {
          await tapInPage(find.bySemanticsLabel(field));
          expect(calendar, findsOneWidget);
        }

        Future<void> close(String button) async {
          await tester.tap(
            find.descendant(of: calendar, matching: find.text(button)),
          );
          await settle(tester);
          expect(calendar, findsNothing);
        }

        await tapInPage(find.text('기간 지정'));
        await show('모집 기간 시작일');
        final dialog = tester.getRect(calendar);
        expect(dialog.left, greaterThanOrEqualTo(0));
        expect(
          dialog.right,
          lessThanOrEqualTo(hinge?.left ?? size.width - sideBar),
        );
        expect(dialog.bottom, lessThanOrEqualTo(size.height));
        await close('선택');
        final first = controller.draft.recruitmentDateFrom;
        expect(first, isNotNull);
        expect(controller.draft.recruitmentDateTo, isNull);

        // It cannot end before it begins.
        await show('모집 기간 종료일');
        expect(tester.widget<DatePickerDialog>(calendar).firstDate, first);
        await close('취소');
        await show('모집 기간 시작일');
        await close('취소');
        expect(controller.draft.recruitmentDateFrom, first);

        await tapInPage(find.byTooltip('모집 기간 시작일 지우기'));
        expect(controller.filter, const SearchFilter());
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [390.0, 360.0]) {
    testWidgets('everything is large enough to tap on a phone $width wide', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      filters.updateFilter(
        SearchFilter(
          host: moonlight,
          eventDateFrom: DateTime(2027),
          recruitment: RecruitmentFilter.dateRange,
          recruitmentDateTo: DateTime(2027, 1, 20),
        ),
      );
      await open(tester, size: Size(width, 2400));
      expect(
        tester.getTopLeft(find.text('12월')).dy,
        tester.getTopLeft(find.text('5월')).dy,
        reason: 'the months are in one row',
      );
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantics.dispose();
    });
  }

  testWidgets('has room on a small phone with the largest text', (
    tester,
  ) async {
    filters.updateFilter(
      SearchFilter(
        host: const Host(
          id: 3,
          name:
              'International Nursing Association for Clinical Simulation '
              'and Learning',
        ),
        typeCodes: const {'CONFERENCE', 'SEMINAR', 'WEBINAR'},
        eventDateFrom: DateTime(2026, 12, 31),
        eventDateTo: DateTime(2027, 2, 10),
        recruitment: RecruitmentFilter.dateRange,
        recruitmentDateFrom: DateTime(2027, 1, 10),
        recruitmentDateTo: DateTime(2027, 1, 20),
        showEnded: false,
      ),
    );
    await open(tester, size: const Size(320, 7000), textScale: 3, isDark: true);
    expect(tester.takeException(), isNull);
    expect(
      findText(
        '12월 31일~2월 10일에 열리는 종료되지 않은 1월 10일~20일에 모집하는 '
        'International Nursing Association for Clinical Simulation '
        'and Learning 주최 학술대회 외 2가지 행사',
      ),
      findsOneWidget,
    );
  });
}
