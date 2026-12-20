import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/views/job_filter_view.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Filters extends JobFilterService {
  @override
  // Nothing a test picks is stored.
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  late JobFilterService filters;
  late Object? result;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    filters = Get.put<JobFilterService>(_Filters());
    result = null;
  });
  tearDown(Get.reset);

  /// Opens the filter page the way [arguments] says, from a list behind it.
  Future<JobFilterViewController> open(
    WidgetTester tester, {
    Object? arguments,
  }) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        builder: (_, child) =>
            DuoLayoutScope(data: const DuoLayoutData(), child: child!),
        home: Scaffold(
          body: TextButton(
            onPressed: () async =>
                result = await Get.to(() => const JobFilterView()),
            child: const Text('목록'),
          ),
        ),
      ),
    );
    final controller = Get.put(JobFilterViewController(arguments: arguments));
    await tester.tap(find.text('목록'));
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('only the job list’s own filter limits the distance', (
    tester,
  ) async {
    await open(tester, arguments: const JobFilterDistance(nearby: false));
    expect(find.text('현재 위치 기준'), findsOneWidget);
    expect(find.text('50km'), findsOneWidget);
  });

  testWidgets('bookmarks have no place to measure from', (tester) async {
    await open(tester);
    expect(find.text('현재 위치 기준'), findsNothing);

    await tester.tap(find.text('필터 적용'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('a widget’s list has no place to measure from', (tester) async {
    await open(
      tester,
      arguments: const JobFilter(workRegions: {WorkRegion.busan}),
    );
    expect(find.text('현재 위치 기준'), findsNothing);
  });

  testWidgets('a distance picked with nearby off says the place is found', (
    tester,
  ) async {
    final controller = await open(
      tester,
      arguments: const JobFilterDistance(nearby: false, radiusKm: null),
    );
    expect(controller.isRadiusSelected(null), isTrue);
    expect(find.textContaining('현재 위치를 확인'), findsNothing);

    await tester.tap(find.text('5km'));
    await tester.pumpAndSettle();
    expect(controller.isRadiusSelected(5), isTrue);
    expect(find.textContaining('현재 위치를 확인'), findsOneWidget);

    await tester.tap(find.text('필터 적용'));
    await tester.pumpAndSettle();
    expect(result, isA<JobFilterDistance>());
    final picked = result! as JobFilterDistance;
    expect(picked.nearby, isTrue);
    expect(picked.radiusKm, 5);
  });

  testWidgets('nearby on shows its radius, and reset lifts it', (tester) async {
    filters.updateFilter(const JobFilter(workRegions: {WorkRegion.seoul}));
    final controller = await open(
      tester,
      arguments: const JobFilterDistance(nearby: true, radiusKm: 10),
    );
    expect(controller.isRadiusSelected(10), isTrue);
    // The place is known already, so nothing more is said.
    expect(find.textContaining('현재 위치를 확인'), findsNothing);

    await tester.tap(find.text('초기화'));
    await tester.pumpAndSettle();
    expect(controller.isRadiusSelected(null), isTrue);

    await tester.tap(find.text('필터 적용'));
    await tester.pumpAndSettle();
    final picked = result! as JobFilterDistance;
    expect(picked.nearby, isTrue);
    expect(picked.radiusKm, isNull);
    expect(filters.filter, const JobFilter());
  });
}
