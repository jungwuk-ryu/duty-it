import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/home/widgets/no_search_item_indicator.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/job/bindings/job_filter_binding.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/new_nurse_jobs_controller.dart';
import 'package:duty_it/app/modules/job/views/job_filter_view.dart';
import 'package:duty_it/app/modules/job/views/job_view.dart';
import 'package:duty_it/app/modules/job/widgets/list/new_nurse_board.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:duty_it/app/widgets/job_posting_tile.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/shown_text.dart';

class _Api extends ApiClient {
  List<JobPosting> postings = const [];
  bool isDown = false;

  /// What each call searched for, or how it was sorted.
  final calls = <String>[];

  /// What answers wait for, when a test wants to look at the page meanwhile.
  Completer<void>? held;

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
    calls.add(searchKeyword ?? field);
    await held?.future;
    if (isDown) return RequestFail(null);
    return RequestSuccess(
      JobPostingsResponse(
        jobs: [
          for (final job in postings)
            if ((workRegions.isEmpty || workRegions.contains(job.workRegion)) &&
                '${job.title} ${job.companyName}'.contains(searchKeyword ?? ''))
              job,
        ],
        pageInfo: CursorPageInfo(
          hasNext: false,
          nextCursor: null,
          pageSize: size,
        ),
      ),
    );
  }
}

class _Analytics extends Fake implements FirebaseAnalytics {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Jobs extends JobViewController {
  _Jobs({super.auth});
  @override
  FirebaseAnalytics get analytics => _Analytics();
}

class _Filters extends JobFilterService {
  @override
  // The storage-backed production lifecycle is intentionally bypassed here.
  // ignore: must_call_super
  void onInit() {}
}

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  bool isLoggined() => false;
}

class _Main extends GetxController implements MainViewController {
  @override
  final RxInt pageIndex = 1.obs;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Seven hospitals after new nurses, the first to close on top and the newest
/// first of those that close together.
final _recruitments = [
  for (final (index, (name, day, region)) in const [
    ('한빛병원', '20261222', WorkRegion.seoul),
    ('무지개병원', '20261224', WorkRegion.daegu),
    ('고래병원', '20261224', WorkRegion.seoul),
    ('구름병원', '20261228', WorkRegion.jeju),
    ('파도병원', '20261229', WorkRegion.seoul),
    ('노을병원', '20270104', WorkRegion.busan),
    ('새벽병원', '20270111', WorkRegion.seoul),
  ].indexed)
    JobPosting(
      id: 120 - index,
      companyName: name,
      title: '2027년 신규 간호사 모집',
      receiptCloseDt: day,
      workRegion: region,
      postedAt: DateTime(2026, 12, 14),
    ),
];

final _others = [
  JobPosting(
    id: 1,
    companyName: '별빛병원',
    title: '병동 간호사',
    careerDescription: '경력무관',
    workdayWorkhrCont: '3교대',
    salaryDescription: '연봉 4,000만원 이상',
    receiptCloseDt: '20261223',
    workRegion: WorkRegion.seoul,
    postedAt: DateTime(2026, 12, 22, 9),
  ),
  JobPosting(
    id: 2,
    companyName: '숲속의원',
    title: '외래 간호사',
    careerDescription: '경력 3년 이상',
    workdayWorkhrCont: '09:00~18:00, 주 5일 근무',
    receiptCloseDt: '채용시까지',
    workRegion: WorkRegion.seoul,
    postedAt: DateTime(2026, 12, 21, 9),
  ),
  JobPosting(
    id: 3,
    companyName: '들꽃요양병원',
    title: '나이트 전담 간호사',
    careerDescription: '경력무관',
    receiptCloseDt: '채용시까지',
    workRegion: WorkRegion.jeju,
    postedAt: DateTime(2026, 12, 21, 8),
  ),
  JobPosting(
    id: 4,
    companyName: '마루병원',
    title: '간호사 모집',
    receiptCloseDt: '채용시까지',
    workRegion: WorkRegion.seoul,
    postedAt: DateTime(2026, 12, 18),
  ),
];

void main() {
  late _Api api;
  late _Filters filters;
  late FakeAppSettings settings;
  late FakeFirebaseAuth auth;
  late JobViewController jobs;

  setUp(() {
    // One in the afternoon in Korea, on a Tuesday.
    JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 4);
    Get.reset();
    Get.testMode = true;
    api = _Api()..postings = [..._others, ..._recruitments];
    filters = _Filters();
    settings = FakeAppSettings();
    auth = FakeFirebaseAuth();
    Get.put<ApiClient>(api);
    Get.put<AuthService>(_Auth());
    Get.put<JobFilterService>(filters);
    Get.put<AppSettingsService>(settings);
    Get.put<MainViewController>(_Main());
    jobs = Get.put<JobViewController>(_Jobs(auth: auth));
    Get.put(NewNurseJobsController(auth: auth));
  });

  tearDown(() async {
    JobPostingX.clock = DateTime.now;
    Get.reset();
    await auth.changes.close();
  });

  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(390, 2400),
    double textScale = 1,
    TargetPlatform platform = TargetPlatform.iOS,
    bool isDark = false,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: (isDark ? AppTheme.dark : AppTheme.light).copyWith(
          platform: platform,
        ),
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
        home: const Scaffold(body: JobView()),
        getPages: [
          GetPage(
            name: Routes.JOB_FILTER,
            page: () => const JobFilterView(),
            binding: JobFilterBinding(),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The employers of the list, from the top.
  List<String> listed(WidgetTester tester) => [
    for (final tile in tester.widgetList<JobPostingTile>(
      find.byType(JobPostingTile),
    ))
      tile.job.companyName,
  ];

  Finder onBoard(Finder finder) =>
      find.descendant(of: find.byType(NewNurseBoard), matching: finder);

  testWidgets('a student says so once, and has the page to themselves', (
    tester,
  ) async {
    await show(tester);
    expect(listed(tester), hasLength(11));
    expect(findText('전체 공고'), findsOneWidget);

    await tester.tap(find.text('예비 간호사'));
    await tester.pumpAndSettle();
    expect(find.text('모두 볼게요'), findsNothing);
    expect(filters.filter.careerFilters, {JobCareerFilter.graduate});
    expect(listed(tester), isNot(contains('숲속의원')));
    expect(findText('경력 필수를 뺀 공고'), findsOneWidget);
    expect(findTextContaining('면허가 나온 뒤에'), findsOneWidget);
    expect(find.semantics.byLabel('예비 간호사를 위한 전국 병원·시설 공고'), findsOne);

    // Back to everyone's list, it does not ask again.
    jobs.applyFilter(const JobFilter());
    await tester.pumpAndSettle();
    expect(listed(tester), contains('숲속의원'));
    expect(find.text('모두 볼게요'), findsNothing);
  });

  testWidgets('whoever would rather see all of them is not asked again', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.text('모두 볼게요'));
    await tester.pumpAndSettle();
    expect(find.text('모두 볼게요'), findsNothing);
    expect(filters.filter, const JobFilter());
    expect(settings.jobCareerAnswered.value, isTrue);
    expect(api.calls.where((call) => call == 'CREATED_AT'), hasLength(1));
  });

  group('hospitals recruiting new nurses', () {
    setUp(() => settings.jobCareerAnswered.value = true);

    testWidgets('come in the order they close, each day told once', (
      tester,
    ) async {
      await show(tester);
      expect(onBoard(findText('한빛병원')), findsOneWidget);
      expect(onBoard(find.text('오늘')), findsOneWidget);
      expect(onBoard(find.text('2일 뒤')), findsOneWidget);
      expect(onBoard(find.text('12.24 목')), findsOneWidget);
      expect(onBoard(findText('구름병원')), findsNothing);

      await tester.tap(find.text('4건 더 보기'));
      await tester.pumpAndSettle();
      final tops = [
        for (final job in _recruitments)
          tester.getTopLeft(onBoard(findText(job.companyName))).dy,
      ];
      expect(tops, [...tops]..sort());
      await tester.tap(find.text('접기'));
      await tester.pumpAndSettle();
      expect(onBoard(findText('구름병원')), findsNothing);
    });

    testWidgets('are more at first for someone new', (tester) async {
      filters.updateFilter(
        const JobFilter(careerFilters: {JobCareerFilter.graduate}),
      );
      await show(tester);
      expect(onBoard(findText('파도병원')), findsOneWidget);
      expect(onBoard(find.text('2건 더 보기')), findsOneWidget);
    });

    testWidgets('are told apart where one of them has several', (tester) async {
      api.postings = [
        _recruitments.first,
        _recruitments.first.copyWith(id: 200, title: '2027년 신규 간호사 추가 모집'),
        _recruitments[1],
      ];
      await show(tester);
      expect(onBoard(findText('2027년 신규 간호사 모집')), findsOneWidget);
      expect(onBoard(findText('2027년 신규 간호사 추가 모집')), findsOneWidget);
    });

    testWidgets('elsewhere are a tap away where none is near', (tester) async {
      filters.updateFilter(
        const JobFilter(
          careerFilters: {JobCareerFilter.graduate},
          workRegions: {WorkRegion.gangwon},
        ),
      );
      await show(tester);
      expect(onBoard(findTextContaining('강원 병원·시설에서는')), findsOneWidget);
      await tester.tap(find.text('전국 공고 7건 보기'));
      await tester.pumpAndSettle();
      expect(onBoard(findText('한빛병원')), findsOneWidget);
      expect(onBoard(findTextContaining('전국에서')), findsOneWidget);

      // Another place without any says so again.
      filters.updateFilter(
        filters.filter.copyWith(workRegions: {WorkRegion.ulsan}),
      );
      await tester.pumpAndSettle();
      expect(onBoard(findTextContaining('울산 병원·시설에서는')), findsOneWidget);
      expect(onBoard(findText('한빛병원')), findsNothing);
    });

    testWidgets('leave without a word when there are none', (tester) async {
      api.postings = _others;
      await show(tester);
      expect(findText('지금 신규 간호사를 뽑는 곳'), findsNothing);
    });

    testWidgets('are not for the experienced, nor above a search', (
      tester,
    ) async {
      filters.updateFilter(
        const JobFilter(careerFilters: {JobCareerFilter.threeToFive}),
      );
      await show(tester);
      expect(findText('지금 신규 간호사를 뽑는 곳'), findsNothing);
      expect(findText('경력을 찾는 공고'), findsOneWidget);

      filters.updateFilter(const JobFilter());
      await tester.pumpAndSettle();
      expect(findText('지금 신규 간호사를 뽑는 곳'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '외래');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(findText('지금 신규 간호사를 뽑는 곳'), findsNothing);
      expect(findText('‘외래’ 검색 결과'), findsOneWidget);
      expect(listed(tester), ['숲속의원']);
    });
  });

  group('the filter page', () {
    setUp(() => settings.jobCareerAnswered.value = true);

    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.byTooltip('필터'));
      await tester.pumpAndSettle();
    }

    testWidgets('counts the postings the list then shows', (tester) async {
      await show(tester);
      await open(tester);
      await tester.tap(find.text('수도권'));
      await tester.tap(find.text('신규'));
      await tester.pumpAndSettle();
      // All in 서울 but the one that asks for three years.
      expect(findText('공고 6개 보기'), findsOneWidget);

      await tester.tap(find.byType(AppNormalButton));
      await tester.pumpAndSettle();
      expect(listed(tester), hasLength(6));
      expect(findText('신규 간호사'), findsOneWidget);
      expect(findText('수도권'), findsOneWidget);

      // Closed without applying, it leaves the list alone.
      await open(tester);
      await tester.tap(find.text('제주'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('뒤로 가기'));
      await tester.pumpAndSettle();
      expect(listed(tester), hasLength(6));
    });

    testWidgets('counts within the search it was opened from', (tester) async {
      await show(tester);
      await tester.enterText(find.byType(TextField), '외래');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      await open(tester);
      expect(findText('공고 보기'), findsOneWidget);
      await tester.tap(find.text('서울'));
      await tester.pumpAndSettle();
      expect(findText('공고 1개 보기'), findsOneWidget);
    });
  });

  group('the headline', () {
    setUp(() => settings.jobCareerAnswered.value = true);

    testWidgets('changes where to look', (tester) async {
      await show(tester);
      await tester.tap(findText('전국'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('제주').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('적용하기'));
      await tester.pumpAndSettle();
      expect(filters.filter.workRegions, {WorkRegion.jeju});
      expect(listed(tester), ['들꽃요양병원', '구름병원']);
      expect(find.semantics.byLabel('간호사를 위한 제주 병원·시설 공고'), findsOne);
    });

    testWidgets('changes whom it is for, down to the years', (tester) async {
      await show(tester);
      await tester.tap(findText('간호사'));
      await tester.pumpAndSettle();
      // Experience asks how much before it applies.
      await tester.tap(find.text('경력 간호사'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3~5년 차'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('적용하기'));
      await tester.pumpAndSettle();
      expect(filters.filter.careerFilters, {JobCareerFilter.threeToFive});
      expect(findText('3~5년 차 간호사'), findsOneWidget);
    });

    testWidgets('keeps whom else the filter page has it for', (tester) async {
      const careers = {JobCareerFilter.graduate, JobCareerFilter.oneToThree};
      filters.updateFilter(const JobFilter(careerFilters: careers));
      await show(tester);
      await tester.tap(findText('예비·1~3년 차 간호사'));
      await tester.pumpAndSettle();
      for (final (option, isChosen) in [
        ('예비 간호사', true),
        ('신규 간호사', false),
        ('경력 간호사', true),
        ('모두 보기', false),
      ]) {
        expect(
          tester.getSemantics(find.text(option)),
          // An iPhone goes by the second.
          isSemantics(isChecked: isChosen, isSelected: isChosen),
          reason: option,
        );
      }
      await tester.tap(find.text('적용하기'));
      await tester.pumpAndSettle();
      expect(filters.filter.careerFilters, careers);

      // A choice on the sheet itself is for that one alone.
      await tester.tap(findText('예비·1~3년 차 간호사'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('경력 간호사'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('적용하기'));
      await tester.pumpAndSettle();
      expect(filters.filter.careerFilters, {JobCareerFilter.oneToThree});
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('changes what kind of employer', (tester) async {
      await show(tester);
      await tester.tap(findText('병원·시설'));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('요양병원')),
        isSemantics(hasTapAction: true, isEnabled: true, isChecked: false),
      );
      await tester.tap(find.text('요양병원'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('적용하기'));
      await tester.pumpAndSettle();
      expect(listed(tester), ['들꽃요양병원']);
    });

    testWidgets('is left alone by a sheet that is closed', (tester) async {
      await show(tester);
      await tester.tap(findText('전국'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('제주').last);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(filters.filter, const JobFilter());
    });
  });

  group('the shifts', () {
    setUp(() => settings.jobCareerAnswered.value = true);

    Finder shift(String label) => find.bySemanticsLabel('$label 근무 공고');

    testWidgets('leave out the ones that are switched off', (tester) async {
      await show(tester);
      await tester.tap(shift('나이트'));
      await tester.pumpAndSettle();
      expect(listed(tester), [
        '숲속의원',
      ], reason: 'one rotates, one is all nights and the others do not say');
      // Which the end of the list owns up to.
      expect(find.text('근무 시간을 알 수 있는 공고만 보여드렸어요.'), findsOneWidget);

      await tester.tap(shift('데이'));
      await tester.pumpAndSettle();
      expect(listed(tester), isEmpty);
      await tester.tap(find.text('모든 근무 보기'));
      await tester.pumpAndSettle();
      expect(listed(tester), hasLength(11));
    });

    testWidgets('are switches that can be used', (tester) async {
      await show(tester);
      expect(
        tester.getSemantics(shift('나이트')),
        isSemantics(hasTapAction: true, isEnabled: true, isToggled: true),
      );
    });

    testWidgets('have what the headline leaves out under them', (tester) async {
      final semantics = tester.ensureSemantics();
      const seoul = JobFilter(
        careerFilters: {JobCareerFilter.graduate},
        workRegions: {WorkRegion.seoul},
        facilityTypes: {FacilityType.hospital},
      );
      filters.updateFilter(
        seoul.copyWith(employmentTypes: {JobEmploymentType.fullTime}),
      );
      await show(tester);
      Matcher isOn(bool isOn) => isSemantics(isSelected: isOn);
      final button = find.byTooltip('필터');
      expect(find.byType(Chip), findsOneWidget);
      expect(find.widgetWithText(Chip, '정규직'), findsOneWidget);
      expect(tester.getSemantics(button), isOn(true));

      await tester.tap(find.byTooltip('고용 형태 필터 해제'));
      await tester.pumpAndSettle();
      expect(filters.filter, seoul);
      expect(find.byType(Chip), findsNothing);
      expect(tester.getSemantics(button), isOn(false));
      semantics.dispose();
    });

    testWidgets('are never all off', (tester) async {
      await show(tester);
      for (final label in ['데이', '이브닝', '나이트']) {
        await tester.tap(shift(label));
        await tester.pumpAndSettle();
      }
      expect(filters.filter.shifts, isEmpty);
      expect(listed(tester), hasLength(11));
      expect(ShiftTime.values.every(filters.filter.allowsShift), isTrue);
    });
  });

  group('the list', () {
    setUp(() => settings.jobCareerAnswered.value = true);

    testWidgets('is told by the days the postings came in', (tester) async {
      await show(tester);
      for (final day in [
        '오늘 들어온 공고',
        '어제 들어온 공고',
        '12월 18일 금요일',
        '12월 14일 월요일',
      ]) {
        expect(find.text(day), findsOneWidget, reason: day);
      }
      expect(
        tester.getTopLeft(find.text('어제 들어온 공고')).dy,
        lessThan(tester.getTopLeft(findText('외래 간호사')).dy),
      );

      jobs.sortingType = JobSortingType.salary;
      await tester.pumpAndSettle();
      expect(find.text('오늘 들어온 공고'), findsNothing);
    });

    testWidgets('has no such days side by side, where one could start '
        'anywhere', (tester) async {
      await show(tester, size: const Size(1024, 2000));
      expect(listed(tester), hasLength(11));
      expect(find.text('오늘 들어온 공고'), findsNothing);
    });

    testWidgets('finds a word past the conditions in one tap', (tester) async {
      filters.updateFilter(const JobFilter(workRegions: {WorkRegion.jeju}));
      await show(tester);
      await tester.enterText(find.byType(TextField), '별빛');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(findText('지금 조건 안에서만 찾았어요.'), findsOneWidget);
      await tester.tap(findText('전체 공고에서 찾기'));
      await tester.pumpAndSettle();
      expect(listed(tester), ['별빛병원']);
    });

    testWidgets('can be asked for again when the server was out of reach', (
      tester,
    ) async {
      api.isDown = true;
      await show(tester);
      // A missing Crashlytics plugin must not throw past the retry state.
      await jobs.fetchNextPage(clearPage: true);
      expect(jobs.pagingState.error, isNotNull);
      // Nor does the snackbar of debug builds stay.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(findText('공고를 불러오지 못했어요'), findsOneWidget);
      expect(findText('지금 신규 간호사를 뽑는 곳'), findsNothing);

      api.isDown = false;
      await tester.tap(findText('다시 시도'));
      await tester.pumpAndSettle();
      expect(listed(tester), hasLength(11));
      expect(findText('지금 신규 간호사를 뽑는 곳'), findsOneWidget);
    });

    /// Pulls the list down far enough to fetch it again, and lets go.
    Future<void> pull(WidgetTester tester) async {
      final finger = await tester.startGesture(const Offset(200, 300));
      for (var step = 0; step < 20; step++) {
        await finger.moveBy(const Offset(0, 16));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CupertinoActivityIndicator ||
              widget is CircularProgressIndicator,
        ),
        findsOneWidget,
      );
      await finger.up();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('is fetched again when pulled down on ${platform.name}', (
        tester,
      ) async {
        await show(tester, size: const Size(390, 844), platform: platform);
        final before = api.calls.length;
        await pull(tester);
        await tester.pumpAndSettle();
        expect(
          api.calls.skip(before),
          unorderedEquals(['CREATED_AT', '신규', '신입']),
        );
        expect(jobs.scrollController.offset, 0);
      });
    }

    testWidgets('is not called empty before it is known when pulled', (
      tester,
    ) async {
      await show(tester);
      api.isDown = true;
      await jobs.fetchNextPage(clearPage: true);
      expect(jobs.pagingState.error, isNotNull);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(findText('공고를 불러오지 못했어요'), findsOneWidget);

      api.isDown = false;
      final answer = api.held = Completer<void>();
      await pull(tester);
      expect(find.byType(JobPostingTilesLoading), findsOneWidget);
      expect(find.byType(EmptyStateMessage), findsNothing);
      expect(find.byType(NoSearchItemIndicator), findsNothing);

      answer.complete();
      await tester.pumpAndSettle();
      expect(listed(tester), hasLength(11));
    });

    testWidgets('is not listed twice when pulled while it loads', (
      tester,
    ) async {
      await show(tester);
      final first = api.held = Completer<void>();
      unawaited(jobs.fetchNextPage(clearPage: true));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(JobPostingTilesLoading), findsOneWidget);

      final second = api.held = Completer<void>();
      await pull(tester);
      first.complete();
      await tester.pump();
      second.complete();
      await tester.pumpAndSettle();
      expect(listed(tester), hasLength(11));
    });
  });

  group('fits', () {
    Future<void> scrollThrough(WidgetTester tester) async {
      final position = jobs.scrollController.position;
      while (position.pixels < position.maxScrollExtent) {
        position.jumpTo(
          (position.pixels + 400).clamp(0, position.maxScrollExtent),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    }

    testWidgets('a small phone with the largest text', (tester) async {
      await show(tester, size: const Size(320, 640), textScale: 3);
      expect(tester.takeException(), isNull);
      await scrollThrough(tester);
    });

    testWidgets('a dark tablet', (tester) async {
      await show(tester, size: const Size(1366, 1024), isDark: true);
      expect(tester.takeException(), isNull);
      // The hospitals stand beside the conditions, not under them.
      expect(
        tester.getTopLeft(find.byType(NewNurseBoard)).dy,
        lessThan(tester.getTopLeft(find.byType(HomeSearchBar)).dy),
      );
      await scrollThrough(tester);
    });

    testWidgets('a wide window, without letting go of what is typed', (
      tester,
    ) async {
      await show(tester, size: const Size(1024, 1000));
      final field = find.byType(TextField);
      await tester.tap(field);
      await tester.pump();
      await tester.enterText(field, '외래');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(findText('지금 신규 간호사를 뽑는 곳'), findsNothing);
      final editable = tester.state<EditableTextState>(
        find.byType(EditableText),
      );
      expect(editable.widget.focusNode.hasFocus, isTrue);

      // Nor does turning it.
      tester.view.physicalSize = const Size(700, 1000);
      await tester.pumpAndSettle();
      expect(editable.mounted, isTrue);
      expect(editable.widget.focusNode.hasFocus, isTrue);
    });
  });
}
