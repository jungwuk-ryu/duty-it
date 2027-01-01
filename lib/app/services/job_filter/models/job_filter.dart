import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'job_filter.freezed.dart';
part 'job_filter.g.dart';

enum JobCareerFilter {
  /// Nursing students about to graduate, who have no licence yet.
  graduate('예비 간호사'),

  /// Licensed nurses who have not worked yet.
  entry('신규 간호사'),
  oneToThree('경력 1~3년'),
  threeToFive('경력 3~5년'),
  fiveToTen('경력 5~10년'),
  tenPlus('경력 10년 이상'),

  /// Only read from filters saved before [entry] took these postings in.
  noPreference('경력 무관');

  final String displayName;

  const JobCareerFilter(this.displayName);

  /// Whether it is about nurses who have worked.
  bool get isExperienced => switch (this) {
    oneToThree || threeToFive || fiveToTen || tenPlus => true,
    graduate || entry || noPreference => false,
  };
}

const List<JobCareerFilter> supportedJobFilterCareers = [
  JobCareerFilter.graduate,
  JobCareerFilter.entry,
  JobCareerFilter.oneToThree,
  JobCareerFilter.threeToFive,
  JobCareerFilter.fiveToTen,
  JobCareerFilter.tenPlus,
];

const List<JobEmploymentType> supportedJobFilterEmploymentTypes = [
  JobEmploymentType.fullTime,
  JobEmploymentType.contract,
];

const List<WorkRegion> supportedJobFilterWorkRegions = [
  WorkRegion.seoul,
  WorkRegion.gyeonggi,
  WorkRegion.incheon,
  WorkRegion.daejeon,
  WorkRegion.sejong,
  WorkRegion.chungnam,
  WorkRegion.chungbuk,
  WorkRegion.gwangju,
  WorkRegion.jeonnam,
  WorkRegion.jeonbuk,
  WorkRegion.daegu,
  WorkRegion.gyeongbuk,
  WorkRegion.busan,
  WorkRegion.ulsan,
  WorkRegion.gyeongnam,
  WorkRegion.gangwon,
  WorkRegion.jeju,
];

@freezed
abstract class JobFilter with _$JobFilter {
  const factory JobFilter({
    @Default(<JobCareerFilter>{}) Set<JobCareerFilter> careerFilters,
    @Default(<WorkRegion>{}) Set<WorkRegion> workRegions,
    @Default(<JobEmploymentType>{}) Set<JobEmploymentType> employmentTypes,
    @Default(<FacilityType>{}) Set<FacilityType> facilityTypes,

    /// The shifts someone would work. Empty for any, told or not.
    @Default(<ShiftTime>{}) Set<ShiftTime> shifts,
    @Default(true) bool showClosed,
  }) = _JobFilter;

  factory JobFilter.fromJson(Map<String, Object?> json) =>
      _$JobFilterFromJson(json);
}

extension JobFilterShifts on JobFilter {
  /// What the bookmarks are kept to. They are few and picked by hand, so the
  /// shifts the job list is kept to hide none of them.
  JobFilter get forBookmarks => copyWith(shifts: const {});

  bool allowsShift(ShiftTime shift) => shifts.isEmpty || shifts.contains(shift);

  /// With [shift] left out, or let back in. Leaving out the last one lets all
  /// of them back in, since nothing is worked at no time.
  JobFilter togglingShift(ShiftTime shift) {
    final allowed = {...ShiftTime.values.where(allowsShift)};
    if (!allowed.remove(shift)) allowed.add(shift);
    return copyWith(
      shifts: allowed.length == ShiftTime.values.length ? const {} : allowed,
    );
  }
}
