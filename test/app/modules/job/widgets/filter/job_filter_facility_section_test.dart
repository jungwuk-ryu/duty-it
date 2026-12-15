import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_facility_section.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Filters extends JobFilterService {
  @override
  // The storage-backed production lifecycle is intentionally bypassed here.
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  tearDown(Get.reset);

  testWidgets('picks several kinds of employer, or all of them', (
    tester,
  ) async {
    Get.put<JobFilterService>(_Filters());
    final controller = Get.put(JobFilterViewController());
    await tester.pumpWidget(
      const GetMaterialApp(home: Scaffold(body: JobFilterFacilitySection())),
    );

    await tester.tap(find.text('병원·의원'));
    await tester.tap(find.text('요양병원'));
    await tester.pump();
    expect(controller.filter.facilityTypes, {
      FacilityType.hospital,
      FacilityType.careHospital,
    });

    await tester.tap(find.text('요양병원'));
    await tester.pump();
    expect(controller.filter.facilityTypes, {FacilityType.hospital});

    await tester.tap(find.text('전체'));
    await tester.pump();
    expect(controller.filter.facilityTypes, isEmpty);
  });
}
