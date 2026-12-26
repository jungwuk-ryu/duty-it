import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await LocalBox.init(JobFilterService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    await LocalBox(JobFilterService.storageBoxName).erase();
  });

  tearDown(Get.reset);

  test('a retired service cannot overwrite newer choices', () async {
    final old = Get.put(JobFilterService());
    await Get.delete<JobFilterService>(force: true);
    final active = Get.put(JobFilterService());
    active.updateFilter(const JobFilter(shifts: {ShiftTime.day}));
    old.resetFilter();

    final box = LocalBox(JobFilterService.storageBoxName);
    expect(box.read<Map>('filter')?['shifts'], ['day']);
  });

  test('unknown choices and fields survive unrelated changes', () async {
    final box = LocalBox(JobFilterService.storageBoxName);
    final saved = {
      'careerFilters': ['entry', 'futureCareer'],
      'workRegions': ['SEOUL', null, 'NEW_REGION'],
      'employmentTypes': false,
      'futureOption': 10,
    };
    await box.write('filter', saved);
    final service = Get.put(JobFilterService());
    expect(service.filter.careerFilters, {JobCareerFilter.entry});
    expect(service.filter.workRegions, {WorkRegion.seoul});
    expect(service.filter.employmentTypes, isEmpty);
    expect(box.read('filter'), saved);

    service.updateFilter(service.filter.copyWith(shifts: {ShiftTime.day}));
    expect(box.read('filter'), {...saved, 'shifts': ['day']});
    Get.reset();
    final restored = Get.put(JobFilterService());
    expect(restored.filter.shifts, {ShiftTime.day});
    restored.resetFilter();
    expect(box.hasData('filter'), isFalse);
  });

  test('normalizes unsupported cached job filter values', () async {
    final box = LocalBox(JobFilterService.storageBoxName);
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
    final box = LocalBox(JobFilterService.storageBoxName);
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
    final box = LocalBox(JobFilterService.storageBoxName);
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
    final box = LocalBox(JobFilterService.storageBoxName);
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
