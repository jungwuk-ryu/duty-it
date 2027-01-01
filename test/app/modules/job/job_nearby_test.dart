import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/job/bindings/job_filter_binding.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/views/job_filter_view.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/shown_text.dart';

typedef _Call = ({String field, NearbyOrigin? origin, int? radiusKm});

class _Api extends ApiClient {
  final calls = <_Call>[];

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
    calls.add((field: field, origin: origin, radiusKm: radiusKm));
    return RequestSuccess(
      JobPostingsResponse(
        jobs: [
          JobPosting(
            id: 1,
            title: '병동 간호사',
            distanceKm: origin == null ? null : 1.2,
          ),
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

class _Phone implements NearbyLocationSource {
  Completer<Position?>? pending;
  Position? place = Position(
    latitude: 37.5665,
    longitude: 126.978,
    timestamp: DateTime.now(),
    accuracy: 30,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
  LocationPermission permission = LocationPermission.whileInUse;

  @override
  Future<bool> isServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async => permission;
  @override
  Future<Position?> lastKnownPosition() async =>
      pending == null ? place : await pending!.future;
  @override
  Future<Position> currentPosition({required Duration timeLimit}) async =>
      place ?? (throw TimeoutException('no fix'));
  bool approximate = false;

  @override
  Future<bool> isApproximate() async => approximate;
  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openLocationSettings() async => true;
}

class _Prompts implements NearbyPrompts {
  bool agrees = true;
  int asked = 0;
  final explained = <NearbyLocateFailure>[];

  @override
  Future<bool> askConsent() async {
    asked++;
    return agrees;
  }

  bool opensSettings = false;

  @override
  Future<bool> explain(NearbyLocateFailure reason) async {
    explained.add(reason);
    return opensSettings;
  }
}

class _Analytics extends Fake implements FirebaseAnalytics {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Jobs extends JobViewController {
  _Jobs({super.auth, super.nearbyPrompts});
  @override
  FirebaseAnalytics get analytics => _Analytics();
}

class _Filters extends JobFilterService {
  @override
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
  final RxInt pageIndex = 1.obs;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Api api;
  late _Settings settings;
  late _Phone phone;
  late _Prompts prompts;
  late NearbyLocationService nearby;
  late _Filters filters;
  late FakeFirebaseAuth auth;
  late JobViewController jobs;

  Future<void> settle(WidgetTester tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        builder: (_, child) =>
            DuoLayoutScope(data: const DuoLayoutData(), child: child!),
        home: const SizedBox(),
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

  /// Opens the list's filter page and lets it count.
  Future<void> openFilterPage(WidgetTester tester) async {
    unawaited(jobs.openJobFilterPage());
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  Future<void> applyFilter(WidgetTester tester) async {
    await tester.tap(find.byType(AppNormalButton));
    await tester.pumpAndSettle();
  }

  setUp(() {
    Get.reset();
    Get.testMode = true;
    api = _Api();
    settings = _Settings();
    phone = _Phone();
    prompts = _Prompts();
    filters = _Filters();
    auth = FakeFirebaseAuth();
    nearby = NearbyLocationService(
      source: phone,
      consent: settings.locationConsent,
    );
    Get.put<ApiClient>(api);
    Get.put<AuthService>(_Auth());
    Get.put<JobFilterService>(filters);
    Get.put<AppSettingsService>(settings);
    Get.put<MainViewController>(_Main());
    Get.put<NearbyLocationService>(nearby);
    jobs = Get.put<JobViewController>(
      _Jobs(auth: auth, nearbyPrompts: prompts),
    );
  });

  tearDown(() async {
    Get.reset();
    await auth.changes.close();
  });

  testWidgets('nothing about the place is used until the person agrees', (
    tester,
  ) async {
    await settle(tester);
    expect(api.calls.single, (field: 'SALARY', origin: null, radiusKm: null));

    prompts.agrees = false;
    await jobs.turnOnNearby();
    await tester.pumpAndSettle();

    expect(prompts.asked, 1);
    expect(nearby.hasConsent, isFalse);
    expect(jobs.isNearby, isFalse);
    expect(api.calls, hasLength(1));
  });

  testWidgets('nearby sorts by distance and turns back to the saved order', (
    tester,
  ) async {
    await settle(tester);

    await jobs.turnOnNearby();
    await tester.pumpAndSettle();

    expect(nearby.hasConsent, isTrue);
    expect(jobs.sortingType, JobSortingType.nearest);
    final call = api.calls.last;
    expect(call.field, 'DISTANCE');
    expect(call.origin?.toQuery(), {
      'latitude': '37.567',
      'longitude': '126.978',
    });
    expect(jobs.pagingState.items?.single.value.distanceKm, 1.2);
    // Distance is not the order the list opens with next time.
    expect(settings.jobSortingType.value, 'salary');

    // Closing soon, nearby, is a choice of its own.
    jobs.sortingType = JobSortingType.closingSoon;
    await tester.pumpAndSettle();
    expect(api.calls.last.field, 'EXPIRES_AT');
    expect(api.calls.last.origin, isNotNull);

    // Asking again keeps that order.
    await jobs.turnOnNearby();
    await tester.pumpAndSettle();
    expect(jobs.sortingType, JobSortingType.closingSoon);
    expect(prompts.asked, 1);

    jobs.sortingType = JobSortingType.nearest;
    await tester.pumpAndSettle();
    jobs.turnOffNearby();
    await tester.pumpAndSettle();
    expect(jobs.isNearby, isFalse);
    expect(jobs.sortingType, JobSortingType.closingSoon);
    expect(api.calls.last, (field: 'EXPIRES_AT', origin: null, radiusKm: null));
    expect(jobs.pagingState.items?.single.value.distanceKm, isNull);
  });

  testWidgets("the sheet's buttons are in the app's font", (tester) async {
    phone.approximate = true;
    await settle(tester);
    await jobs.turnOnNearby();
    unawaited(NearbySheet.show(jobs));
    await tester.pumpAndSettle();

    for (final button in ['다시 찾기', '정확한 위치 켜기']) {
      expect(fontOf(tester, find.text(button)), FontFamily.pretendard);
    }
  });

  testWidgets('choosing nearest first finds the place', (tester) async {
    await settle(tester);
    nearby.giveConsent();

    jobs.sortingType = JobSortingType.nearest;
    await tester.pumpAndSettle();

    expect(prompts.asked, 0);
    expect(jobs.isNearby, isTrue);
    expect(api.calls.last.field, 'DISTANCE');
  });

  testWidgets('the radius is kept and widened one step at a time', (
    tester,
  ) async {
    await settle(tester);
    await jobs.turnOnNearby();
    await tester.pumpAndSettle();

    jobs.setNearbyRadius(5);
    await tester.pumpAndSettle();
    expect(api.calls.last.radiusKm, 5);
    expect(settings.jobNearbyRadiusKm.value, 5);
    expect(jobs.widerNearbyRadius, 10);

    jobs.setNearbyRadius(50);
    expect(jobs.widerNearbyRadius, isNull);

    jobs.setNearbyRadius(null);
    await tester.pumpAndSettle();
    expect(api.calls.last.radiusKm, isNull);
    expect(settings.jobNearbyRadiusKm.value, 0);
  });

  testWidgets('a distance picked on the filter page turns nearby on', (
    tester,
  ) async {
    await settle(tester);

    // Any distance with nearby off asks for nothing.
    jobs.applyFilterDistance(const JobFilterDistance(nearby: false));
    await tester.pumpAndSettle();
    expect(prompts.asked, 0);
    expect(api.calls, hasLength(1));

    jobs.applyFilterDistance(
      const JobFilterDistance(nearby: true, radiusKm: 5),
    );
    await tester.pumpAndSettle();
    expect(prompts.asked, 1);
    expect(jobs.isNearby, isTrue);
    expect(jobs.sortingType, JobSortingType.nearest);
    expect(api.calls.last.field, 'DISTANCE');
    expect(api.calls.last.radiusKm, 5);
    expect(settings.jobNearbyRadiusKm.value, 5);
  });

  testWidgets('a distance picked with nearby on only moves the radius', (
    tester,
  ) async {
    await settle(tester);
    await jobs.turnOnNearby();
    await tester.pumpAndSettle();
    final calls = api.calls.length;

    // The same distance again asks nothing more of the server.
    jobs.applyFilterDistance(const JobFilterDistance(nearby: true));
    await tester.pumpAndSettle();
    expect(api.calls, hasLength(calls));

    jobs.applyFilterDistance(
      const JobFilterDistance(nearby: true, radiusKm: 10),
    );
    await tester.pumpAndSettle();
    expect(api.calls.last.radiusKm, 10);

    jobs.applyFilterDistance(const JobFilterDistance(nearby: true));
    await tester.pumpAndSettle();
    expect(jobs.isNearby, isTrue);
    expect(api.calls.last.radiusKm, isNull);
    expect(prompts.asked, 1);
  });

  testWidgets('a place the phone cannot give is explained', (tester) async {
    await settle(tester);
    nearby.giveConsent();
    phone.permission = LocationPermission.deniedForever;

    await jobs.turnOnNearby();
    await tester.pumpAndSettle();

    expect(prompts.explained, [NearbyLocateFailure.deniedForever]);
    expect(jobs.isNearby, isFalse);
    expect(api.calls, hasLength(1));
  });

  /// The person goes to the phone's settings and comes back.
  Future<void> leaveAndComeBack(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('allowing location in the settings shows nearby on the return', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    nearby.giveConsent();
    phone.permission = LocationPermission.deniedForever;
    prompts.opensSettings = true;

    await jobs.turnOnNearby();
    await tester.pumpAndSettle();
    expect(jobs.isNearby, isFalse);

    phone.permission = LocationPermission.whileInUse;
    await leaveAndComeBack(tester);

    expect(jobs.isNearby, isTrue);
    expect(api.calls.last.field, 'DISTANCE');
    expect(prompts.explained, [NearbyLocateFailure.deniedForever]);

    // Only that one return: leaving again later changes nothing.
    jobs.turnOffNearby();
    await leaveAndComeBack(tester);
    expect(jobs.isNearby, isFalse);
  });

  testWidgets('coming back without allowing it asks nothing more', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    nearby.giveConsent();
    phone.permission = LocationPermission.deniedForever;
    prompts.opensSettings = true;

    await jobs.turnOnNearby();
    await tester.pumpAndSettle();
    await leaveAndComeBack(tester);

    expect(jobs.isNearby, isFalse);
    expect(prompts.explained, [NearbyLocateFailure.deniedForever]);
    expect(api.calls, hasLength(1));
  });

  testWidgets('closing the sheet leaves a later return alone', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    nearby.giveConsent();
    phone.permission = LocationPermission.deniedForever;

    await jobs.turnOnNearby();
    await tester.pumpAndSettle();
    phone.permission = LocationPermission.whileInUse;
    await leaveAndComeBack(tester);

    expect(jobs.isNearby, isFalse);
  });

  testWidgets('withdrawing consent stops using the place at once', (
    tester,
  ) async {
    await settle(tester);
    await jobs.turnOnNearby();
    await tester.pumpAndSettle();
    expect(jobs.isNearby, isTrue);

    nearby.withdrawConsent();
    await tester.pumpAndSettle();

    expect(jobs.isNearby, isFalse);
    expect(api.calls.last.origin, isNull);
    expect(api.calls.last.field, 'SALARY');
  });

  for (final withdraw in [true, false]) {
    testWidgets(
      'a delayed location is ignored after ${withdraw ? 'withdrawal' : 'show everything'}',
      (tester) async {
        await settle(tester);
        nearby.giveConsent();
        final pending = phone.pending = Completer<Position?>();
        final accessing = jobs.turnOnNearby();
        await tester.pump();
        expect(jobs.isLocating, isTrue);
        if (withdraw) {
          nearby.withdrawConsent();
        } else {
          jobs.showEverything();
        }
        pending.complete(phone.place);
        await accessing;
        await tester.pumpAndSettle();
        expect(jobs.isNearby, isFalse);
        expect(prompts.explained, isEmpty);
        expect(api.calls.every((call) => call.origin == null), isTrue);
      },
    );
  }

  testWidgets('the open filter stops counting nearby after withdrawal', (
    tester,
  ) async {
    await settle(tester);
    await jobs.turnOnNearby();
    jobs.setNearbyRadius(5);
    await tester.pumpAndSettle();
    await openFilterPage(tester);
    final before = api.calls.length;
    nearby.withdrawConsent();
    await tester.pump();
    final filter = Get.find<JobFilterViewController>();
    expect(filter.isNearby, isFalse);
    filter.selectRegions({WorkRegion.seoul});
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(api.calls.skip(before).every((call) => call.origin == null), isTrue);
    expect(prompts.asked, 1);
  });

  testWidgets('show everything clears the filter and the distance', (
    tester,
  ) async {
    filters.updateFilter(const JobFilter(workRegions: {WorkRegion.seoul}));
    await settle(tester);
    await jobs.turnOnNearby();
    await tester.pumpAndSettle();

    jobs.showEverything();
    await tester.pumpAndSettle();

    expect(jobs.isNearby, isFalse);
    expect(filters.hasFilterChanges(), isFalse);
    expect(api.calls.last.origin, isNull);
  });

  testWidgets('a widget opens its own list without the place', (tester) async {
    await settle(tester);
    await jobs.turnOnNearby();
    await tester.pumpAndSettle();

    jobs.openWith((
      filter: const JobFilter(workRegions: {WorkRegion.busan}),
      sort: JobSortingType.latest,
    ));
    await tester.pumpAndSettle();
    expect(api.calls.last, (field: 'CREATED_AT', origin: null, radiusKm: null));

    jobs.returnToOwnFilter();
    await tester.pumpAndSettle();
    expect(api.calls.last.field, 'DISTANCE');
    expect(api.calls.last.origin, isNotNull);
  });

  testWidgets('the filter page counts what is nearby as the list has it', (
    tester,
  ) async {
    await settle(tester);
    await jobs.turnOnNearby();
    jobs.setNearbyRadius(5);
    await tester.pumpAndSettle();

    await openFilterPage(tester);

    expect(findTextContaining('내 주변 5km'), findsOneWidget);
    expect(findText('공고 1개 보기'), findsOneWidget);
    expect(api.calls.last, (
      field: 'CREATED_AT',
      origin: jobs.nearbyOrigin,
      radiusKm: 5,
    ));
  });

  testWidgets(
    'a widget’s list is no longer nearby once its filter is applied',
    (tester) async {
      await settle(tester);
      await jobs.turnOnNearby();
      jobs.setNearbyRadius(5);
      jobs.openWith((
        filter: const JobFilter(workRegions: {WorkRegion.busan}),
        sort: JobSortingType.latest,
      ));
      await tester.pumpAndSettle();

      await openFilterPage(tester);
      expect(findTextContaining('내 주변'), findsNothing);
      expect(findText('공고 1개 보기'), findsOneWidget);
      expect(api.calls.last.origin, isNull);

      await applyFilter(tester);
      expect(jobs.openedConditions, isNull);
      expect(jobs.filter.workRegions, {WorkRegion.busan});
      expect(jobs.isNearby, isFalse);
      expect(api.calls.last, (field: 'SALARY', origin: null, radiusKm: null));
    },
  );
}
