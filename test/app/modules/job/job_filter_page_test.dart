import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/views/job_filter_view.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_shift_section.dart';
import 'package:duty_it/app/services/job_filter/job_filter_counter.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

class _Filters extends JobFilterService {
  @override
  // Nothing a test picks is stored.
  // ignore: must_call_super
  void onInit() {}
}

/// Gives the pages in turn, whatever is asked for.
class _Api extends ApiClient {
  List<List<JobPosting>> pages = const [[]];
  int calls = 0;

  /// Holds back every page after the first until it completes.
  Completer<void>? rest;

  @override
  void onInit() {}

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
    calls++;
    final page = int.parse(cursor ?? '0');
    if (page > 0) await rest?.future;
    final hasNext = page + 1 < pages.length;
    return RequestSuccess(
      JobPostingsResponse(
        jobs: pages[page],
        pageInfo: CursorPageInfo(
          hasNext: hasNext,
          nextCursor: hasNext ? '${page + 1}' : null,
          pageSize: size,
        ),
      ),
    );
  }
}

/// Has a number when the test gives it one.
class _Counter extends JobFilterCounter {
  Completer<JobFilterCount?> answer = Completer();

  @override
  Future<JobFilterCount?> count(
    JobFilter filter, {
    int? radiusKm,
    required void Function(JobFilterCount? soFar) onWait,
    required bool Function() isCurrent,
  }) => answer.future;
}

int _lastId = 0;

JobPosting _posting(String company, {String hours = ''}) =>
    JobPosting.fromJson({
      'id': ++_lastId,
      'wantedTitle': '간호사 모집',
      'workdayWorkhrCont': hours,
      'company': {'corpNm': company},
    });

void main() {
  late JobFilterService filters;
  late _Api api;
  late Object? result;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    filters = Get.put<JobFilterService>(_Filters());
    api = Get.put<ApiClient>(_Api()) as _Api;
    result = null;
  });
  tearDown(Get.reset);

  /// Opens the filter page of [scope]'s list, with that list behind it.
  Future<JobFilterViewController> open(
    WidgetTester tester, {
    JobFilterScope scope = const JobFilterScope(),
    JobFilterCounter? counter,
    Size size = const Size(390, 1800),
    double textScale = 1,
    DuoLayoutData layout = const DuoLayoutData(),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              displayFeatures: layout.displayFeatures(media),
            ),
            child: DuoLayoutScope(data: layout, child: child!),
          );
        },
        home: Scaffold(
          body: TextButton(
            onPressed: () async =>
                result = await Get.to(() => const JobFilterView()),
            child: const Text('목록'),
          ),
        ),
      ),
    );
    final controller = Get.put(
      JobFilterViewController(arguments: scope, counter: counter),
    );
    await tester.tap(find.text('목록'));
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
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

  testWidgets('with nothing set it is every posting, not a number', (
    tester,
  ) async {
    await open(tester);

    expect(findText('간호사를 위한\n전국 병원·시설 공고'), findsOneWidget);
    expect(findText('전체 공고 보기'), findsOneWidget);
    expect(canReset(tester), isFalse);
    expect(api.calls, 0);
  });

  testWidgets('a search and bookmarks are not every posting', (tester) async {
    for (final (scope, label) in const [
      (JobFilterScope(searchKeyword: '수술실'), '공고 보기'),
      (JobFilterScope(isBookmarks: true), '북마크한 공고 보기'),
    ]) {
      await open(tester, scope: scope);
      expect(findText(label), findsOneWidget);
      await apply(tester);
      Get.delete<JobFilterViewController>();
    }
  });

  testWidgets('what is picked makes a sentence and a number', (tester) async {
    api.pages = [
      [
        _posting('무지개병원', hours: '주간 09:00 ~ 18:00'),
        _posting('무지개병원', hours: '3교대'),
        _posting('고래요양원', hours: '주간 09:00 ~ 18:00'),
      ],
    ];
    await open(tester);

    await tap(tester, '예비');
    await tap(tester, '신규');
    expect(findText('예비·신규 간호사를 위한\n전국 병원·시설 공고'), findsOneWidget);
    expect(findText('경력 필수 공고는 빼고 볼게요'), findsOneWidget);

    await tap(tester, '수도권');
    await tap(tester, '강원');
    await tap(tester, '병원·의원');
    await tap(tester, '정규직');
    expect(findText('예비·신규 간호사를 위한\n서울 외 3곳 병원·의원 정규직 공고'), findsOneWidget);
    expect(findText('공고 2개 보기'), findsOneWidget);

    await tap(tester, '나이트');
    expect(
      findText('예비·신규 간호사를 위한\n나이트 없는 서울 외 3곳 병원·의원 정규직 공고'),
      findsOneWidget,
    );
    expect(
      findText('나이트 없는 자리가 있는 공고를 볼게요\n근무 시간을 알 수 없는 공고는 빠져요'),
      findsOneWidget,
    );
    expect(findText('공고 1개 보기'), findsOneWidget);

    await apply(tester);
    expect(result, isTrue);
    expect(
      filters.filter,
      const JobFilter(
        careerFilters: {JobCareerFilter.graduate, JobCareerFilter.entry},
        workRegions: {
          WorkRegion.seoul,
          WorkRegion.gyeonggi,
          WorkRegion.incheon,
          WorkRegion.gangwon,
        },
        employmentTypes: {JobEmploymentType.fullTime},
        facilityTypes: {FacilityType.hospital},
        shifts: {ShiftTime.day, ShiftTime.evening},
      ),
    );
  });

  testWidgets('a second tap takes a pick back', (tester) async {
    final controller = await open(tester);

    for (final label in ['예비', '제주', '요양병원', '이브닝']) {
      await tap(tester, label);
      expect(controller.isAnySet, isTrue, reason: label);
      await tap(tester, label);
      expect(controller.filter, const JobFilter(), reason: label);
    }
    await tap(tester, '계약직');
    expect(controller.filter.employmentTypes, {JobEmploymentType.contract});
    await tap(tester, '상관없음');
    expect(controller.filter, const JobFilter());
  });

  testWidgets('says how many there are so far while it counts on', (
    tester,
  ) async {
    api
      ..rest = Completer()
      ..pages = [
        [_posting('무지개병원'), _posting('고래요양원')],
        [_posting('하늘병원')],
      ];
    await open(tester);

    await tester.tap(find.text('병원·의원'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(findText('이 조건으로 보기'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 300));
    expect(findText('공고 1개 이상 보기'), findsOneWidget);

    api.rest!.complete();
    await tester.pumpAndSettle();
    expect(findText('공고 2개 보기'), findsOneWidget);
  });

  testWidgets('no number stays that is about other conditions', (tester) async {
    final counter = _Counter();
    await open(tester, counter: counter);
    await tester.tap(find.text('병원·의원'));
    counter.answer.complete(const JobFilterCount(32));
    await tester.pumpAndSettle();
    expect(findText('공고 32개 보기'), findsOneWidget);

    // One that is counted at once goes without a word in between.
    counter.answer = Completer();
    await tester.tap(find.text('나이트'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(findText('공고 32개 보기'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 50));
    expect(findText('이 조건으로 보기'), findsOneWidget);

    counter.answer.complete(const JobFilterCount(12));
    await tester.pumpAndSettle();
    expect(findText('공고 12개 보기'), findsOneWidget);
  });

  testWidgets('counts no further once it is closed', (tester) async {
    api
      ..rest = Completer()
      ..pages = [
        for (var page = 0; page < 3; page++) [_posting('고래요양원')],
      ];
    await open(tester);
    await tester.tap(find.text('병원·의원'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.calls, 2);

    Get.back<void>();
    await tester.pumpAndSettle();
    await Get.delete<JobFilterViewController>();
    api.rest!.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(api.calls, 2);
  });

  testWidgets('nothing left names the condition to take out', (tester) async {
    api.pages = [
      [
        _posting('무지개병원', hours: '3교대'),
        _posting('고래요양원', hours: '주간 09:00 ~ 18:00'),
        _posting('고래요양원', hours: '주간 09:00 ~ 18:00'),
      ],
    ];
    filters.updateFilter(
      const JobFilter(
        shifts: {ShiftTime.day},
        facilityTypes: {FacilityType.hospital},
      ),
    );
    final controller = await open(tester);

    expect(findText('지금은 맞는 공고가 없어요'), findsOneWidget);
    expect(findText('이 조건으로 보기'), findsOneWidget);

    await tap(tester, '기관 조건을 빼면 2개');
    expect(controller.filter, const JobFilter(shifts: {ShiftTime.day}));
    expect(findText('지금은 맞는 공고가 없어요'), findsNothing);
    expect(findText('공고 2개 보기'), findsOneWidget);
  });

  testWidgets('among bookmarks, it counts and speaks of them alone', (
    tester,
  ) async {
    api.pages = [
      [_posting('무지개병원', hours: '3교대')],
    ];
    await open(tester, scope: const JobFilterScope(isBookmarks: true));
    await tap(tester, '병원·의원');
    expect(findText('북마크한 공고 1개 보기'), findsOneWidget);
    await tap(tester, '병원·의원');
    await tap(tester, '요양병원');
    expect(findText('북마크 중에는 맞는 공고가 없어요'), findsOneWidget);
  });

  testWidgets('bookmarks are kept to no shifts, and leave the list’s alone', (
    tester,
  ) async {
    const shifts = {ShiftTime.day};
    filters.updateFilter(
      const JobFilter(shifts: shifts, workRegions: {WorkRegion.seoul}),
    );
    await open(tester, scope: const JobFilterScope(isBookmarks: true));
    expect(find.byType(JobFilterShiftSection), findsNothing);
    expect(findText('간호사를 위한\n서울 병원·시설 공고'), findsOneWidget);

    await tap(tester, '초기화');
    await apply(tester);
    expect(filters.filter, const JobFilter(shifts: shifts));
  });

  testWidgets('reset lifts every condition, and applies on the button', (
    tester,
  ) async {
    const saved = JobFilter(
      careerFilters: {JobCareerFilter.tenPlus},
      workRegions: {WorkRegion.seoul},
      // Saved by a version that let both be picked.
      employmentTypes: {JobEmploymentType.fullTime, JobEmploymentType.contract},
    );
    filters.updateFilter(saved);
    await open(tester);
    expect(findText('10년 차 이상 간호사를 위한\n서울 병원·시설 정규직·계약직 공고'), findsOneWidget);

    await tap(tester, '초기화');
    expect(findText('전체 공고 보기'), findsOneWidget);
    expect(canReset(tester), isFalse);
    expect(filters.filter, saved);

    await apply(tester);
    expect(filters.filter, const JobFilter());
  });

  testWidgets('reads out what is picked and which shifts are left', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    filters.updateFilter(
      const JobFilter(
        careerFilters: {JobCareerFilter.oneToThree},
        shifts: {ShiftTime.day, ShiftTime.evening},
      ),
    );
    await open(tester);

    expect(
      tester.getSemantics(find.text('1~3년')),
      isSemantics(label: '경력 1~3년 차', isButton: true, isSelected: true),
    );
    expect(
      tester.getSemantics(find.text('예비')),
      isSemantics(label: '예비 간호사', isButton: true, isSelected: false),
    );
    for (final (shift, isOn) in [('데이', true), ('나이트', false)]) {
      expect(
        tester.getSemantics(find.text(shift)),
        isSemantics(
          label: '$shift 근무 공고',
          hasToggledState: true,
          isToggled: isOn,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
    }
    expect(
      find.bySemanticsLabel('1~3년 차 간호사를 위한 나이트 없는 전국 병원·시설 공고'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('with large text only the button stays in sight', (tester) async {
    for (final (scale, staysInSight) in [(1.0, true), (3.0, false)]) {
      await open(tester, size: const Size(320, 640), textScale: scale);
      expect(
        findText('간호사를 위한\n전국 병원·시설 공고'),
        staysInSight ? findsOneWidget : findsNothing,
        reason: '$scale',
      );
      expect(find.byType(AppNormalButton).hitTestable(), findsOneWidget);

      await tester.scrollUntilVisible(
        staysInSight ? find.text('계약직') : findText('간호사를 위한\n전국 병원·시설 공고'),
        300,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.takeException(), isNull);
      await apply(tester);
      Get.delete<JobFilterViewController>();
    }
  });

  testWidgets('a phone on its side keeps the button in sight', (tester) async {
    await open(tester, size: const Size(844, 390));

    expect(find.byType(AppNormalButton).hitTestable(), findsOneWidget);
    // The sentence would leave no room for what it is about.
    expect(findText('간호사를 위한\n전국 병원·시설 공고'), findsNothing);
    final career = tester.getRect(find.text('예비'));
    expect(career.top, lessThan(390));
    expect(tester.takeException(), isNull);
  });

  testWidgets('half open, everything is on one side of the hinge', (
    tester,
  ) async {
    const hinge = Rect.fromLTWH(480, 0, 24, 720);
    for (final edge in ['left', 'right']) {
      await open(
        tester,
        size: const Size(1000, 720),
        layout: DuoLayoutData(
          isDuo: true,
          verticalBarEdge: edge,
          divisions: const [hinge],
          obstructions: [Rect.fromLTWH(edge == 'left' ? 0 : 928, 0, 72, 152)],
        ),
      );
      final page = [
        for (final shown in [
          find.text('예비'),
          find.text('제주'),
          findText('간호사를 위한\n전국 병원·시설 공고'),
          find.byType(AppNormalButton),
        ])
          tester.getRect(shown),
      ].reduce((all, one) => all.expandToInclude(one));
      expect(
        page.right <= hinge.left || page.left >= hinge.right,
        isTrue,
        reason: '$edge: $page',
      );
      expect(tester.takeException(), isNull);
      await apply(tester);
      await Get.delete<JobFilterViewController>();
    }
  });

  group('distance', () {
    testWidgets('only the job list’s own filter limits it', (tester) async {
      await open(
        tester,
        scope: const JobFilterScope(distance: JobFilterDistance(nearby: false)),
      );
      expect(find.text('현재 위치에서'), findsOneWidget);
      expect(find.text('50km'), findsOneWidget);
    });

    testWidgets('bookmarks have no place to measure from', (tester) async {
      await open(tester, scope: const JobFilterScope(isBookmarks: true));
      expect(find.text('현재 위치에서'), findsNothing);

      await apply(tester);
      expect(result, isTrue);
    });

    testWidgets('a widget’s list has no place to measure from', (tester) async {
      final controller = await open(
        tester,
        scope: const JobFilterScope(
          opened: JobFilter(workRegions: {WorkRegion.busan}, showClosed: false),
        ),
      );
      expect(find.text('현재 위치에서'), findsNothing);
      expect(findText('간호사를 위한\n부산 병원·시설 공고'), findsOneWidget);

      // What a widget leaves out is no condition of the person's.
      await tap(tester, '부산');
      expect(controller.isAnySet, isFalse);
    });

    testWidgets('picked with nearby off, it says the place is found', (
      tester,
    ) async {
      final controller = await open(
        tester,
        scope: const JobFilterScope(distance: JobFilterDistance(nearby: false)),
      );
      expect(controller.radiusKm, isNull);
      expect(findTextContaining('현재 위치를 확인'), findsNothing);

      await tap(tester, '5km');
      expect(controller.radiusKm, 5);
      expect(findTextContaining('현재 위치를 확인'), findsOneWidget);
      expect(findText('간호사를 위한\n내 주변 5km 병원·시설 공고'), findsOneWidget);
      // Nobody knows how many there are around a place not found yet.
      expect(findText('이 조건으로 보기'), findsOneWidget);
      expect(api.calls, 0);

      await apply(tester);
      expect(result, isA<JobFilterDistance>());
      final picked = result! as JobFilterDistance;
      expect(picked.nearby, isTrue);
      expect(picked.radiusKm, 5);
    });

    testWidgets('there is no number without a place to measure from', (
      tester,
    ) async {
      api.pages = [
        [_posting('무지개병원')],
      ];
      await open(
        tester,
        scope: const JobFilterScope(
          distance: JobFilterDistance(nearby: true, radiusKm: 10),
        ),
      );
      expect(findText('이 조건으로 보기'), findsOneWidget);
      expect(api.calls, 0);
    });

    testWidgets('nearby on shows its radius, and reset lifts it', (
      tester,
    ) async {
      api.pages = [
        [_posting('무지개병원')],
      ];
      filters.updateFilter(const JobFilter(workRegions: {WorkRegion.seoul}));
      final controller = await open(
        tester,
        scope: JobFilterScope(
          distance: const JobFilterDistance(nearby: true, radiusKm: 10),
          origin: NearbyOrigin(
            latitude: 37.5,
            longitude: 127,
            approximate: false,
            foundAt: DateTime(2026),
          ),
        ),
      );
      expect(controller.radiusKm, 10);
      expect(findText('간호사를 위한\n내 주변 10km 서울 병원·시설 공고'), findsOneWidget);
      expect(findText('공고 1개 보기'), findsOneWidget);
      // The place is known already, so nothing more is said of finding it.
      expect(findTextContaining('현재 위치를 확인'), findsNothing);
      expect(findTextContaining('주소가 확인된'), findsOneWidget);

      await tap(tester, '초기화');
      expect(controller.radiusKm, isNull);
      expect(findText('간호사를 위한\n내 주변 병원·시설 공고'), findsOneWidget);
      expect(findText('공고 보기'), findsOneWidget);

      await apply(tester);
      final picked = result! as JobFilterDistance;
      expect(picked.nearby, isTrue);
      expect(picked.radiusKm, isNull);
      expect(filters.filter, const JobFilter());
    });
  });
}
