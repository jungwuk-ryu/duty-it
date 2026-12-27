import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';

/// The list's conditions in the words of its headline: "예비 간호사를 위한
/// 수도권 병원 공고".
abstract final class JobConditionWords {
  /// What a list is kept to by [filter], but for the shifts: switches above
  /// it hold those. Under the headline, only what that leaves out.
  static List<FilterCondition<JobFilter>> conditions(
    JobFilter filter, {
    bool isUnderHeadline = false,
  }) => [
    if (!isUnderHeadline) ...[
      if (filter.careerFilters.isNotEmpty)
        FilterCondition(
          name: '경력',
          label: who(filter.careerFilters),
          without: filter.copyWith(careerFilters: const {}),
        ),
      if (filter.workRegions.isNotEmpty)
        FilterCondition(
          name: '지역',
          label: where(filter),
          without: filter.copyWith(workRegions: const {}),
        ),
      if (!_isAny(filter.facilityTypes))
        FilterCondition(
          name: '기관',
          label: what(filter.facilityTypes),
          without: filter.copyWith(facilityTypes: const {}),
        ),
    ],
    if (contract(filter.employmentTypes) case final contract?)
      FilterCondition(
        name: '고용 형태',
        label: contract,
        without: filter.copyWith(employmentTypes: const {}),
      ),
  ];

  /// `간호사`, `예비 간호사`, `예비·신규 간호사`, `1~3년 차 간호사`.
  static String who(Set<JobCareerFilter> careers) {
    final experienced = careers.where((career) => career.isExperienced);
    final kinds = [
      if (careers.contains(JobCareerFilter.graduate)) '예비',
      if (careers.contains(JobCareerFilter.entry)) '신규',
      if (experienced.length == 1)
        years(experienced.single)
      else if (experienced.isNotEmpty)
        '경력',
    ];
    return kinds.isEmpty ? '간호사' : '${kinds.join('·')} 간호사';
  }

  /// `1~3년 차`, `10년 차 이상`.
  static String years(JobCareerFilter career) => switch (career) {
    JobCareerFilter.oneToThree => '1~3년 차',
    JobCareerFilter.threeToFive => '3~5년 차',
    JobCareerFilter.fiveToTen => '5~10년 차',
    JobCareerFilter.tenPlus => '10년 차 이상',
    JobCareerFilter.graduate ||
    JobCareerFilter.entry ||
    JobCareerFilter.noPreference => career.displayName,
  };

  /// `나이트 없는`, `데이만 하는`. Null while any shifts will do.
  static String? when(Set<ShiftTime> shifts) {
    if (shifts.length == 1) return '${shifts.single.label}만 하는';
    final left = [
      for (final shift in ShiftTime.values)
        if (!shifts.contains(shift)) shift,
    ];
    return left.length == 1 ? '${left.single.label} 없는' : null;
  }

  /// `전국`, `수도권`, `서울 외 2곳`.
  static String where(JobFilter filter) =>
      WidgetRegions.label(filter.workRegions);

  /// `병원·시설`, `요양병원`, `병원·요양병원`.
  static String what(Set<FacilityType> facilities) {
    if (_isAny(facilities)) return '병원·시설';
    if (facilities.length == 1) {
      final only = facilities.single;
      return only == FacilityType.other ? '그 외 기관' : only.displayName;
    }
    return [
      for (final type in FacilityType.values)
        if (facilities.contains(type))
          switch (type) {
            FacilityType.hospital => '병원',
            FacilityType.careHospital => '요양병원',
            FacilityType.careFacility => '요양원',
            FacilityType.other => '그 외',
          },
    ].join('·');
  }

  static bool _isAny(Set<FacilityType> facilities) =>
      facilities.isEmpty || facilities.length == FacilityType.values.length;

  /// The names people know each kind of employer by.
  static String examplesOf(FacilityType type) => switch (type) {
    FacilityType.hospital => '대학병원, 종합병원, 의원',
    FacilityType.careHospital => '요양병원, 노인전문병원',
    FacilityType.careFacility => '요양원, 주간보호센터, 방문간호',
    FacilityType.other => '기업, 교육원, 산후조리원 등',
  };

  /// `정규직`. Null while any contract will do.
  static String? contract(Set<JobEmploymentType> types) => types.isEmpty
      ? null
      : [
          for (final type in supportedJobFilterEmploymentTypes)
            if (types.contains(type)) type.displayName,
        ].join('·');
}
