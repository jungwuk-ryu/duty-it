import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_filter_view_controller.dart';
import 'package:duty_it/app/modules/volunteer/views/volunteer_filter_view.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_volunteer_server.dart';
import '../../../helpers/shown_text.dart';

class _Filters extends VolunteerFilterService {
  @override
  // Nothing a test picks is stored.
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  late VolunteerFilterService filters;
  late FakeVolunteerServer server;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    // Noon in Korea, on a Sunday.
    VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 3);
    filters = Get.put<VolunteerFilterService>(_Filters());
    server = Get.put<ApiClient>(FakeVolunteerServer()) as FakeVolunteerServer;
  });
  tearDown(() {
    VolunteerListing.clock = DateTime.now;
    Get.reset();
  });

  /// Opens the filter page with a list behind it.
  Future<VolunteerFilterViewController> open(
    WidgetTester tester, {
    String? searchKeyword,
    Size size = const Size(390, 2400),
    double textScale = 1,
    bool isDark = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: isDark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: TextButton(
            onPressed: () => Get.to(() => const VolunteerFilterView()),
            child: const Text('목록'),
          ),
        ),
      ),
    );
    final controller = Get.put(
      VolunteerFilterViewController(searchKeyword: searchKeyword),
    );
    await tester.tap(find.text('목록'));
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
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
    expect(findText('간호학생·간호사를 위한\n전국 보건·의료 봉사'), findsOneWidget);
    expect(findText('봉사 보기'), findsOneWidget);
    expect(canReset(tester), isFalse);
    expect(server.calls, isEmpty);
    // Under the choice of everybody, what that adds to the others.
    expect(findText('면허가 필요한 봉사도 포함'), findsOneWidget);
  });

  testWidgets('what is picked makes a sentence and a number', (tester) async {
    const weekend = {Weekday.saturday, Weekday.sunday};
    const morning = {VolunteerTimeSlot.morning};
    server.programs = [
      volunteerProgram(1, weekdays: weekend, timeSlots: morning),
      volunteerProgram(2, weekdays: weekend),
      volunteerProgram(
        3,
        weekdays: weekend,
        timeSlots: morning,
        eligibleFor: {VolunteerEligibility.all, VolunteerEligibility.nurse},
      ),
      volunteerProgram(4, region: WorkRegion.jeju, weekdays: weekend),
    ];
    final controller = await open(tester);

    await tap(tester, '간호학생');
    expect(findText('간호학생을 위한\n전국 보건·의료 봉사'), findsOneWidget);
    expect(findText('봉사 3개 보기'), findsOneWidget);

    // The days of the week stand above their columns.
    await tester.tap(find.bySemanticsLabel('매주 토요일'));
    await tester.tap(find.bySemanticsLabel('매주 일요일'));
    await tester.pumpAndSettle();
    await tap(tester, '오전');
    await tap(tester, '수도권');
    expect(findText('간호학생을 위한\n주말 오전에 하는 수도권 보건·의료 봉사'), findsOneWidget);
    // The one whose hours nobody can tell is in the list too, after it.
    expect(findText('봉사 1개 보기'), findsOneWidget);
    expect(findText('요일·시간을 알 수 없는 봉사는 뒤에'), findsOneWidget);
    expect(canReset(tester), isTrue);

    expect(filters.filter, const VolunteerFilter(), reason: 'not applied yet');
    await apply(tester);
    expect(find.byType(VolunteerFilterView), findsNothing);
    expect(
      filters.filter,
      const VolunteerFilter(
        eligibility: VolunteerEligibility.nursingStudent,
        regions: {WorkRegion.seoul, WorkRegion.gyeonggi, WorkRegion.incheon},
        freeTime: VolunteerFreeTime(weekdays: weekend, timeSlots: morning),
      ),
    );
    expect(controller.draft, filters.filter);
  });

  testWidgets('a day of the week is all of its days, less those taken out', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = await open(tester);
    bool isPicked(String label) => tester
        .getSemantics(find.bySemanticsLabel(label))
        .flagsCollection
        .isSelected
        .toBoolOrNull()!;

    await tester.tap(find.bySemanticsLabel('매주 토요일'));
    await tester.pumpAndSettle();
    expect(isPicked('매주 토요일'), isTrue);
    expect(isPicked('1월 2일 토요일'), isTrue);
    expect(isPicked('1월 23일 토요일'), isTrue);
    expect(findTextContaining('토요일에 하는'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('1월 2일 토요일'));
    await tester.pumpAndSettle();
    expect(isPicked('매주 토요일'), isFalse);
    expect(isPicked('1월 2일 토요일'), isFalse);
    expect(isPicked('1월 9일 토요일'), isTrue);
    expect(controller.draft.freeTime.days, {
      for (final day in [9, 16, 23]) DateTime.utc(2027, 1, day),
    });
    expect(findTextContaining('1월 9일·16일·23일에 하는'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('today and holidays are told apart', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.bySemanticsLabel('12월 27일 일요일, 오늘'), findsOneWidget);
    expect(find.bySemanticsLabel('1월 1일 금요일, 공휴일'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a page left open overnight goes on from the new day', (
    tester,
  ) async {
    final controller = await open(tester);
    VolunteerListing.clock = () => DateTime.utc(2026, 12, 28, 3);
    await tester.tap(find.bySemanticsLabel('12월 27일 일요일, 오늘'));
    await tester.pumpAndSettle();
    expect(controller.draft, const VolunteerFilter(), reason: 'it is over');
    expect(find.bySemanticsLabel('12월 28일 월요일, 오늘'), findsOneWidget);
  });

  for (final width in [390.0, 360.0]) {
    testWidgets('everything is large enough to tap on a phone $width wide', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final controller = await open(tester, size: Size(width, 2400));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

      // In the gap between two days.
      final day = tester.getRect(find.bySemanticsLabel('1월 6일 수요일'));
      await tester.tapAt(day.centerRight - const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(controller.draft.freeTime.days, {DateTime.utc(2027, 1, 6)});
      semantics.dispose();
    });
  }

  testWidgets('nothing left names the condition to take out', (tester) async {
    server.programs = [
      for (var id = 1; id <= 7; id++)
        volunteerProgram(id, region: WorkRegion.busan),
    ];
    final controller = await open(tester);
    await tap(tester, '제주');
    expect(findText('지금은 맞는 봉사가 없어요'), findsOneWidget);
    expect(findText('이 조건으로 보기'), findsOneWidget);

    await tester.tap(find.textContaining('지역 조건을 빼면 7개'));
    await tester.pumpAndSettle();
    expect(controller.draft, const VolunteerFilter());
    expect(findText('지금은 맞는 봉사가 없어요'), findsNothing);
  });

  testWidgets('programs nobody can tell the days of are no match', (
    tester,
  ) async {
    server.programs = [volunteerProgram(1), volunteerProgram(2)];
    await open(tester);
    await tester.tap(find.bySemanticsLabel('매주 월요일'));
    await tester.pumpAndSettle();
    expect(findText('시간이 맞는지 확인이 필요한 봉사만 2개 있어요'), findsOneWidget);
    expect(findText('이 조건으로 보기'), findsOneWidget);
  });

  testWidgets('counts within the search it was opened from', (tester) async {
    server.programs = [
      volunteerProgram(1, title: '헌혈 캠페인'),
      volunteerProgram(2),
    ];
    await open(tester, searchKeyword: '헌혈');
    await tap(tester, '수도권');
    expect(findText('봉사 1개 보기'), findsOneWidget);
  });

  testWidgets('has no number while the server is out of reach', (tester) async {
    server
      ..programs = [volunteerProgram(1)]
      ..isUp = () => false;
    await open(tester);
    await tap(tester, '수도권');
    expect(tester.takeException(), isNull);
    expect(findText('이 조건으로 보기'), findsOneWidget);
  });

  testWidgets('kinds of volunteering go in and out, one at least', (
    tester,
  ) async {
    final controller = await open(tester);
    expect(findText('보건·의료 봉사'), findsOneWidget);
    await tap(tester, VolunteerCategory.care.displayName);
    expect(findText('보건·의료·돌봄 봉사'), findsOneWidget);
    await tap(tester, VolunteerCategory.care.displayName);
    expect(controller.draft, const VolunteerFilter());

    await tap(tester, VolunteerCategory.nursing.displayName);
    await tap(tester, VolunteerCategory.medicalSite.displayName);
    await tap(tester, VolunteerCategory.healthCampaign.displayName);
    expect(controller.draft.categories, {VolunteerCategory.healthCampaign});
  });

  testWidgets('where and until when are a choice each', (tester) async {
    final controller = await open(tester);
    await tap(tester, '비대면');
    await tap(tester, '모집 중만');
    expect(findText('간호학생·간호사를 위한\n모집 중인 전국 비대면 보건·의료 봉사'), findsOneWidget);
    expect(controller.draft.online, isTrue);
    expect(controller.draft.includeUpcoming, isFalse);

    await tap(tester, VolunteerCategory.care.displayName);
    await tap(tester, VolunteerCategory.other.displayName);
    expect(findText('간호학생·간호사를 위한\n모집 중인 전국 모든 비대면 봉사'), findsOneWidget);

    await tester.tap(find.text('초기화'));
    await tester.pumpAndSettle();
    expect(controller.draft, const VolunteerFilter());
    expect(canReset(tester), isFalse);
  });

  testWidgets('has room on a small phone with the largest text', (
    tester,
  ) async {
    filters.updateFilter(
      VolunteerFilter(
        eligibility: VolunteerEligibility.nursingStudent,
        regions: const {WorkRegion.gyeonggi, WorkRegion.jeju},
        freeTime: VolunteerFreeTime(
          days: {DateTime.utc(2026, 12, 31), DateTime.utc(2027, 1, 2)},
          timeSlots: const {VolunteerTimeSlot.evening},
        ),
      ),
    );
    await open(tester, size: const Size(320, 5200), textScale: 3, isDark: true);
    expect(tester.takeException(), isNull);
    expect(findTextContaining('12월 31일·1월 2일 저녁에 하는'), findsOneWidget);
  });
}
