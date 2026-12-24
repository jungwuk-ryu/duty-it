import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/job_header.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/shown_text.dart';

class _Api extends ApiClient {
  /// The order and the regions asked for.
  final calls = <String>[];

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
    calls.add([field, for (final region in workRegions) region.name].join(' '));
    return RequestSuccess(
      JobPostingsResponse(
        jobs: [
          JobPosting(id: 1, title: '간호사', companyName: '무지개병원'),
          JobPosting(id: 2, title: '간호사', companyName: '고래요양원'),
        ],
        pageInfo: const CursorPageInfo(
          hasNext: false,
          nextCursor: null,
          pageSize: 10,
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

class _Settings extends FakeAppSettings {
  @override
  // ignore: overridden_fields
  final jobSortingType = FakeSetting('salary');
}

class _Main extends GetxController implements MainViewController {
  @override
  final RxInt pageIndex = 0.obs;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Widgets extends HomeWidgetService {
  _Widgets()
    : super(platform: HomeWidgetPlatform(platform: TargetPlatform.macOS));
  final seen = <JobFilter>[];

  @override
  void jobsSeen(JobFilter filter, {required DateTime at}) => seen.add(filter);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const own = JobFilter(workRegions: {WorkRegion.jeju});
  const opened = (
    filter: JobFilter(
      workRegions: {WorkRegion.seoul, WorkRegion.gyeonggi, WorkRegion.incheon},
      facilityTypes: {FacilityType.hospital},
      showClosed: false,
    ),
    sort: JobSortingType.latest,
  );

  late _Api api;
  late _Filters filters;
  late _Settings settings;
  late _Widgets widgets;
  late FakeFirebaseAuth auth;
  late JobViewController jobs;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    api = _Api();
    filters = _Filters()..updateFilter(own);
    settings = _Settings();
    widgets = _Widgets();
    auth = FakeFirebaseAuth();
    Get.put<ApiClient>(api);
    Get.put<AuthService>(_Auth());
    Get.put<JobFilterService>(filters);
    Get.put<AppSettingsService>(settings);
    Get.put<MainViewController>(_Main());
    Get.put<HomeWidgetService>(widgets);
    jobs = Get.put<JobViewController>(_Jobs(auth: auth));
  });

  tearDown(() async {
    Get.reset();
    await auth.changes.close();
  });

  testWidgets('a widget opens the list under its own conditions, for now', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(body: JobHeader(controller: jobs)),
        getPages: [
          GetPage(name: '/job-filter', page: () => const Text('필터 화면')),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(api.calls.single, 'SALARY jeju');

    jobs.openWith(opened);
    await tester.pumpAndSettle();
    expect(api.calls.last, 'CREATED_AT seoul gyeonggi incheon');
    expect(jobs.pagingState.items?.map((job) => job.value.id), [1]);
    expect(find.semantics.byLabel('간호사를 위한 수도권 병원·의원 공고'), findsOne);

    // Sorting it another way is for now too.
    jobs.sortingType = JobSortingType.closingSoon;
    await tester.pumpAndSettle();
    expect(api.calls.last, startsWith('EXPIRES_AT'));
    expect(settings.jobSortingType.value, 'salary');
    expect(filters.filter, own);

    // So is another place, but not one to measure from.
    await tester.tap(findText('수도권'));
    await tester.pumpAndSettle();
    expect(find.text('내 주변'), findsNothing);
    await tester.tap(find.text('전국'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('적용하기'));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'EXPIRES_AT');
    expect(filters.filter, own);

    // And whom it is for, which is asked about the person's own list yet.
    await tester.tap(findText('간호사'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('예비 간호사'));
    await tester.pumpAndSettle();
    expect(jobs.filter.careerFilters, {JobCareerFilter.graduate});
    expect(filters.filter, own);
    expect(settings.jobCareerAnswered.value, isFalse);

    await tester.tap(find.text('내 조건으로 보기'));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'SALARY jeju');
    expect(find.text('내 조건으로 보기'), findsNothing);
    expect(find.semantics.byLabel('간호사를 위한 제주 병원·시설 공고'), findsOne);
  });

  testWidgets('a search left by a widget loads its list once', (tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
    jobs.searchTextEditingController.text = '수술실';
    await tester.pump(const Duration(seconds: 1));
    expect(api.calls, hasLength(2));

    jobs.openWith(opened);
    await tester.pump(const Duration(seconds: 1));
    expect(jobs.searchQuery.value, isEmpty);
    expect(api.calls, hasLength(3));

    // One typed after that searches again.
    jobs.searchTextEditingController.text = '수술실';
    await tester.pump(const Duration(seconds: 1));
    expect(api.calls, hasLength(4));
  });

  testWidgets('a filter the person applies takes over', (tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
    jobs.openWith(opened);
    await tester.pumpAndSettle();

    filters.updateFilter(const JobFilter(workRegions: {WorkRegion.busan}));
    await tester.pumpAndSettle();
    expect(jobs.openedConditions, isNull);
    expect(api.calls.last, 'SALARY busan');
  });

  testWidgets('the list counts as seen once it is on screen', (tester) async {
    final main = Get.find<MainViewController>();
    await tester.pumpWidget(const GetMaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
    expect(widgets.seen, isEmpty);

    // What the list had before the widget opened it was not looked at.
    jobs.openWith(opened);
    main.pageIndex.value = 1;
    jobs.reportSeen();
    expect(widgets.seen, isEmpty);
    await tester.pumpAndSettle();
    expect(widgets.seen, [opened.filter]);

    // A search leaves postings out.
    jobs.searchTextEditingController.text = '수술실';
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(widgets.seen, hasLength(1));
  });

  testWidgets('the conditions stay reachable with large text', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(body: JobHeader(controller: jobs)),
        ),
      ),
    );
    jobs.openWith(opened);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final word in ['간호사', '수도권', '병원·의원']) {
      await tester.ensureVisible(findText(word));
      expect(findText(word).hitTestable(), findsOneWidget, reason: word);
    }
  });
}
