import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('says which shifts are worked, or which one is not', () {
    for (final (left, words) in [
      ({ShiftTime.night}, '나이트 없는'),
      ({ShiftTime.day}, '데이 없는'),
      ({ShiftTime.evening, ShiftTime.night}, '데이만 하는'),
      ({ShiftTime.day, ShiftTime.evening}, '나이트만 하는'),
    ]) {
      var filter = const JobFilter();
      for (final shift in left) {
        filter = filter.togglingShift(shift);
      }
      expect(JobConditionWords.when(filter.shifts), words);
    }
    expect(JobConditionWords.when(const {}), isNull);
    expect(JobConditionWords.when(ShiftTime.values.toSet()), isNull);
  });

  test('names the contract, in the filter’s order', () {
    expect(JobConditionWords.contract(const {}), isNull);
    expect(JobConditionWords.contract({JobEmploymentType.contract}), '계약직');
    expect(
      JobConditionWords.contract({
        JobEmploymentType.contract,
        JobEmploymentType.fullTime,
      }),
      '정규직·계약직',
    );
  });

  test('names whom and what kinds of employers', () {
    for (final (careers, words) in [
      (const <JobCareerFilter>{}, '간호사'),
      (const {JobCareerFilter.entry, JobCareerFilter.graduate}, '예비·신규 간호사'),
      (const {JobCareerFilter.oneToThree}, '1~3년 차 간호사'),
      (const {JobCareerFilter.oneToThree, JobCareerFilter.tenPlus}, '경력 간호사'),
    ]) {
      expect(JobConditionWords.who(careers), words);
    }
    expect(JobConditionWords.what(const {}), '병원·시설');
    expect(JobConditionWords.what(FacilityType.values.toSet()), '병원·시설');
    expect(JobConditionWords.what(const {FacilityType.other}), '그 외 기관');
    expect(
      JobConditionWords.what(const {
        FacilityType.careFacility,
        FacilityType.hospital,
      }),
      '병원·요양원',
    );
  });

  test('has a chip for each condition but the shifts', () {
    List<String> labelsOf(JobFilter filter, {bool isUnderHeadline = false}) => [
      for (final condition in JobConditionWords.conditions(
        filter,
        isUnderHeadline: isUnderHeadline,
      ))
        condition.label,
    ];

    final filter = const JobFilter(
      careerFilters: {JobCareerFilter.graduate},
      workRegions: {WorkRegion.seoul},
      facilityTypes: {FacilityType.hospital},
      employmentTypes: {JobEmploymentType.fullTime},
    ).togglingShift(ShiftTime.night);
    final labels = labelsOf(filter);
    expect(labels, ['예비 간호사', '서울', '병원·의원', '정규직']);
    expect(labelsOf(filter, isUnderHeadline: true), ['정규직']);
    // Each of which is let go of by itself.
    for (final condition in JobConditionWords.conditions(filter)) {
      expect(labelsOf(condition.without), [
        for (final label in labels)
          if (label != condition.label) label,
      ]);
      expect(condition.without.shifts, filter.shifts);
    }

    expect(labelsOf(const JobFilter()), isEmpty);
    // All kinds are as good as none picked.
    expect(
      labelsOf(JobFilter(facilityTypes: FacilityType.values.toSet())),
      isEmpty,
    );
  });
}
