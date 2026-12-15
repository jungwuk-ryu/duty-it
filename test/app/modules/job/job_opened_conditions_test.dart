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
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_firebase_auth.dart';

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
  late FakeFirebaseAuth auth;
  late JobViewController jobs;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    api = _Api();
    filters = _Filters()..updateFilter(own);
    settings = _Settings();
    auth = FakeFirebaseAuth();
    Get.put<ApiClient>(api);
    Get.put<AuthService>(_Auth());
    Get.put<JobFilterService>(filters);
    Get.put<AppSettingsService>(settings);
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
    expect(find.text('수도권 · 병원·의원'), findsOneWidget);

    // Sorting it another way is for now too.
    jobs.sortingType = JobSortingType.closingSoon;
    await tester.pumpAndSettle();
    expect(api.calls.last, startsWith('EXPIRES_AT'));
    expect(settings.jobSortingType.value, 'salary');
    expect(filters.filter, own);

    await tester.tap(find.text('내 필터'));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'SALARY jeju');
    expect(find.text('수도권 · 병원·의원'), findsNothing);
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
    await tester.ensureVisible(find.text('수도권 · 병원·의원'));
  });
}
