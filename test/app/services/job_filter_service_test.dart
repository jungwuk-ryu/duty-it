import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await GetStorage.init(JobFilterService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    await GetStorage(JobFilterService.storageBoxName).erase();
  });

  tearDown(Get.reset);

  test('normalizes unsupported cached job filter values', () async {
    final box = GetStorage(JobFilterService.storageBoxName);
    await box.write('filter', {
      'careerFilters': ['entry'],
      'workRegions': ['SEOUL', 'ETC'],
      'employmentTypes': ['FULL_TIME', 'PART_TIME', 'INTERN'],
      'showClosed': false,
    });

    Get.put(JobFilterService());

    final service = Get.find<JobFilterService>();
    expect(service.filter.careerFilters, {JobCareerFilter.entry});
    expect(service.filter.workRegions, {WorkRegion.seoul});
    expect(service.filter.employmentTypes, {JobEmploymentType.fullTime});
    // No list has closed postings any more, so it is no condition to keep.
    expect(service.filter.showClosed, isTrue);
  });

  test('takes over a filter saved before students had their own', () async {
    final box = GetStorage(JobFilterService.storageBoxName);
    await box.write('filter', {
      'careerFilters': ['noPreference', 'oneToThree'],
    });

    final service = Get.put(JobFilterService());
    expect(service.filter.careerFilters, {
      JobCareerFilter.entry,
      JobCareerFilter.oneToThree,
    });
    expect(service.filter.shifts, isEmpty);
  });

  test('keeps the shifts someone would work', () async {
    final box = GetStorage(JobFilterService.storageBoxName);
    await box.write(
      'filter',
      const JobFilter(shifts: {ShiftTime.day}).toJson(),
    );

    final service = Get.put(JobFilterService());
    expect(service.filter.shifts, {ShiftTime.day});
    expect(service.hasFilterChanges(), isTrue);

    // All of them is no condition at all.
    service.updateFilter(JobFilter(shifts: ShiftTime.values.toSet()));
    expect(service.filter.shifts, isEmpty);
    expect(service.hasFilterChanges(), isFalse);
  });

  test('keeps the chosen facility types', () async {
    final box = GetStorage(JobFilterService.storageBoxName);
    await box.write(
      'filter',
      const JobFilter(facilityTypes: {FacilityType.careFacility}).toJson(),
    );

    final service = Get.put(JobFilterService());
    expect(service.filter.facilityTypes, {FacilityType.careFacility});
    expect(service.hasFilterChanges(), isTrue);

    service.resetFilter();
    expect(service.hasFilterChanges(), isFalse);
  });
}
