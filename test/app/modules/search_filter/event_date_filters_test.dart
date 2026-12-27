import 'dart:ui'
    show
        DisplayFeature,
        DisplayFeatureType,
        DisplayFeatureState,
        SemanticsAction;

import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/search_filter/controllers/search_filter_view_controller.dart';
import 'package:duty_it/app/modules/search_filter/views/search_filter_view.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_filter_controls.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Filters extends SearchFilterService {
  @override
  // These tests exercise the draft and view without persistent storage.
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  late SearchFilterService service;
  late SearchFilterViewController controller;
  setUp(() {
    Get.reset();
    Get.testMode = true;
    service = Get.put<SearchFilterService>(_Filters());
    controller = Get.put(SearchFilterViewController());
  });
  tearDown(Get.reset);

  test('editing dates is a draft; resetting clears every date and recruitment option', () {
    controller.eventDateFrom = DateTime(2026, 11, 1);
    controller.recruitment = RecruitmentFilter.dateRange;
    expect(controller.canApply, isFalse);
    controller.recruitmentDateTo = DateTime(2026, 11, 10);
    expect(controller.canApply, isTrue);
    expect(service.filter, const SearchFilter());
    controller.recruitmentDateFrom = DateTime(2026, 11, 11);
    expect(controller.canApply, isFalse);
    controller.recruitment = RecruitmentFilter.withoutClosed;
    expect(controller.canApply, isTrue);
    controller.onResetSettingsButtonClicked();
    expect(controller.recruitment, RecruitmentFilter.all);
    expect(controller.eventDateFrom, isNull);
    expect(controller.recruitmentDateFrom, isNull);
    expect(controller.recruitmentDateTo, isNull);
    expect(controller.canApply, isTrue);
  });

  testWidgets(
    'apply keeps one recruitment mode and back discards draft changes',
    (tester) async {
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: TextButton(
              onPressed: () => Get.to(() => const SearchFilterView()),
              child: const Text('열기'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      controller.recruitment = RecruitmentFilter.dateRange;
      controller.recruitmentDateFrom = DateTime(2026, 11, 1);
      controller.recruitment = RecruitmentFilter.withoutClosed;
      await tester.pumpAndSettle();
      await tester.tap(find.text('필터 적용'));
      await tester.pumpAndSettle();
      expect(service.filter.recruitment, RecruitmentFilter.withoutClosed);
      expect(service.filter.recruitmentDateFrom, isNull);
      expect(service.filter.showEnded, isTrue); // Retained for other modes.
      expect(service.filter.includeFinished, isFalse);

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      controller.eventDateFrom = DateTime(2026, 12, 1);
      await tester.tap(find.byTooltip('뒤로 가기'));
      await tester.pumpAndSettle();
      expect(service.filter.eventDateFrom, isNull);
      expect(service.filter.recruitment, RecruitmentFilter.withoutClosed);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final (size, rail, folded, scale) in [
    (const Size(390, 844), false, false, 1.0),
    (const Size(360, 640), false, false, 1.6),
    (const Size(466, 678), true, false, 1.0),
    (const Size(1000, 700), true, true, 1.0),
    (const Size(1280, 800), false, false, 1.0),
  ]) {
    for (final dark in [false, true]) {
      testWidgets(
        'recruitment and localized date selection fit $size / rail $rail / fold $folded / scale $scale / dark $dark',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          const hinge = Rect.fromLTWH(480, 0, 24, 700);
          await tester.pumpWidget(
            GetMaterialApp(
              theme: dark ? AppTheme.dark : AppTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: EdgeInsets.only(right: rail ? 84 : 0),
                  viewPadding: EdgeInsets.only(right: rail ? 84 : 0),
                  textScaler: TextScaler.linear(scale),
                  displayFeatures: [
                    if (folded)
                      const DisplayFeature(
                        bounds: hinge,
                        type: DisplayFeatureType.hinge,
                        state: DisplayFeatureState.postureHalfOpened,
                      ),
                  ],
                ),
                child: DuoLayoutScope(
                  data: DuoLayoutData(
                    isDuo: rail,
                    verticalBarEdge: rail ? 'right' : null,
                    divisions: [if (folded) hinge],
                  ),
                  child: child!,
                ),
              ),
              home: const SearchFilterView(),
            ),
          );
          await tester.tap(find.text('마감 제외'));
          await tester.pumpAndSettle();
          expect(controller.recruitment, RecruitmentFilter.withoutClosed);
          expect(find.textContaining('모집이 끝난 행사는 빼고 보여드려요.'), findsOneWidget);
          expect(find.text('종료된 행사'), findsNothing);
          await tester.tap(find.text('기간 지정'));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<AppNormalButton>(find.byType(AppNormalButton))
                .enabled,
            isFalse,
          );

          final field = find.bySemanticsLabel(RegExp(r'^모집 기간 시작일'));
          await tester.ensureVisible(field);
          await tester.pumpAndSettle();
          expect(
            tester
                .getSemantics(field)
                .getSemanticsData()
                .hasAction(SemanticsAction.tap),
            isTrue,
          );
          await tester.tap(field);
          await tester.pumpAndSettle();
          expect(find.byType(DatePickerDialog), findsOneWidget);
          final dialog = tester.getRect(find.byType(DatePickerDialog));
          expect(dialog.left, greaterThanOrEqualTo(0));
          expect(
            dialog.right,
            lessThanOrEqualTo(folded ? 480 : size.width - (rail ? 84 : 0)),
          );
          expect(dialog.bottom, lessThanOrEqualTo(size.height));
          await tester.tap(
            find.descendant(
              of: find.byType(DatePickerDialog),
              matching: find.text('선택'),
            ),
          );
          await tester.pumpAndSettle();
          expect(controller.recruitmentDateFrom, isNotNull);
          expect(controller.recruitmentDateTo, isNull);
          expect(
            tester
                .widget<AppNormalButton>(find.byType(AppNormalButton))
                .enabled,
            isTrue,
          );

          final selected = controller.recruitmentDateFrom;
          final endField = find.bySemanticsLabel(RegExp(r'^모집 기간 종료일'));
          await tester.ensureVisible(endField);
          await tester.pumpAndSettle();
          await tester.tap(endField);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<DatePickerDialog>(find.byType(DatePickerDialog))
                .firstDate,
            selected,
          );
          await tester.tap(
            find.descendant(
              of: find.byType(DatePickerDialog),
              matching: find.text('취소'),
            ),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(field);
          await tester.pumpAndSettle();
          await tester.tap(field);
          await tester.pumpAndSettle();
          await tester.tap(
            find.descendant(
              of: find.byType(DatePickerDialog),
              matching: find.text('취소'),
            ),
          );
          await tester.pumpAndSettle();
          expect(controller.recruitmentDateFrom, selected);
          await tester.tap(find.byTooltip('모집 기간 시작일 지우기'));
          await tester.pumpAndSettle();
          expect(controller.recruitmentDateFrom, isNull);
          expect(
            tester
                .widget<AppNormalButton>(find.byType(AppNormalButton))
                .enabled,
            isFalse,
          );
          await tester.tap(find.text('초기화'));
          await tester.pumpAndSettle();
          expect(controller.recruitment, RecruitmentFilter.all);
          expect(
            tester
                .widget<AppNormalButton>(find.byType(AppNormalButton))
                .enabled,
            isTrue,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  testWidgets('removing a visible date condition preserves other filters', (
    tester,
  ) async {
    final eventFrom = DateTime(2099, 11, 1);
    service.updateFilter(
      SearchFilter(
        host: const Host(id: 7, name: '주최'),
        typeCodes: {'VOLUNTEER'},
        eventDateFrom: eventFrom,
        recruitment: RecruitmentFilter.withoutClosed,
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: EventFilterControls(
            sort: EventSortingType.latest,
            onSort: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('마감 제외'));
    await tester.pumpAndSettle();
    expect(service.filter.recruitment, RecruitmentFilter.all);
    expect(service.filter.eventDateFrom, eventFrom);
    expect(service.filter.host?.id, 7);
    expect(service.filter.typeCodes, {'VOLUNTEER'});
    await tester.tap(find.byTooltip('행사 기간 필터 해제'));
    await tester.pumpAndSettle();
    expect(service.filter.eventDateFrom, isNull);
    expect(find.text('주최'), findsOneWidget);

    // The switch and a period to apply in give way to each other.
    service.updateFilter(
      service.filter.copyWith(
        recruitment: RecruitmentFilter.dateRange,
        recruitmentDateFrom: eventFrom,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('모집 마감 2099년 11월 1일 이후'), findsOneWidget);
    await tester.tap(find.text('마감 제외'));
    await tester.pumpAndSettle();
    expect(find.text('모집 마감 2099년 11월 1일 이후'), findsNothing);
    expect(service.filter.recruitment, RecruitmentFilter.withoutClosed);
    expect(service.filter.recruitmentDateFrom, isNull);
    expect(service.filter.host?.id, 7);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the types come from the server list and are chosen by code', (
    tester,
  ) async {
    final types = EventTypeCatalogService.ensureRegistered();
    types.catalogRx.value = EventTypeCatalog.listed(const [
      EventTypeInfo(code: 'CONFERENCE', name: '컨퍼런스/학술대회', displayOrder: 10),
      EventTypeInfo(code: 'INTERNSHIP', name: '인턴십·수련', displayOrder: 95),
    ]);
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: TextButton(
            onPressed: () => Get.to(() => const SearchFilterView()),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('인턴십·수련'), findsOneWidget);
    expect(find.text('세미나'), findsNothing);

    await tester.tap(find.text('인턴십·수련'));
    await tester.pump();
    expect(controller.isTypeSelected('INTERNSHIP'), isTrue);
    expect(controller.hasSelectedTypes(), isTrue);

    // A type added while the screen is open shows up in place.
    types.catalogRx.value = EventTypeCatalog.listed(const [
      EventTypeInfo(code: 'CONFERENCE', name: '컨퍼런스/학술대회', displayOrder: 10),
      EventTypeInfo(code: 'SEMINAR', name: '세미나', displayOrder: 20),
      EventTypeInfo(code: 'INTERNSHIP', name: '인턴십·수련', displayOrder: 95),
    ]);
    await tester.pump();
    expect(find.text('세미나'), findsOneWidget);

    await tester.tap(find.text('필터 적용'));
    await tester.pumpAndSettle();
    expect(service.filter.typeCodes, {'INTERNSHIP'});
    expect(tester.takeException(), isNull);
  });
}
