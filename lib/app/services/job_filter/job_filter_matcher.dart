import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_brief.dart';
import 'package:duty_it/app/core/utils/job_list_summary.dart';
import 'package:duty_it/app/core/utils/job_newcomers.dart';
import 'package:duty_it/app/core/utils/job_requirements.dart';
import 'package:duty_it/app/core/utils/job_roster.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';

class JobFilterMatcher {
  const JobFilterMatcher._();

  static JobFilter localOnlyFilter(JobFilter filter) {
    return filter.copyWith(
      workRegions: const <WorkRegion>{},
      employmentTypes: const <JobEmploymentType>{},
    );
  }

  static bool requiresLocalFiltering(JobFilter filter) {
    return filter.careerFilters.isNotEmpty ||
        filter.facilityTypes.isNotEmpty ||
        filter.shifts.isNotEmpty ||
        !filter.showClosed;
  }

  static bool matches(JobPosting job, JobFilter filter) {
    if (!filter.showClosed && job.isClosed) return false;
    if (!_matchesRegion(job, filter.workRegions)) return false;
    if (!_matchesEmploymentType(job, filter.employmentTypes)) return false;
    if (filter.facilityTypes.isNotEmpty &&
        !filter.facilityTypes.contains(job.facilityType)) {
      return false;
    }
    if (filter.careerFilters.isNotEmpty &&
        !filter.careerFilters.any((career) => _matchesCareer(job, career))) {
      return false;
    }
    // Last, since hours take the longest to read.
    return filter.shifts.isEmpty || JobRoster.of(job).keepsTo(filter.shifts);
  }

  static bool _matchesRegion(JobPosting job, Set<WorkRegion> regions) =>
      regions.isEmpty || _regionsOf(job).any(regions.contains);

  static Set<WorkRegion> _regionsOf(JobPosting job) {
    final explicitRegion = job.workRegion;
    if (explicitRegion != null && explicitRegion != WorkRegion.unknown) {
      return {explicitRegion};
    }

    for (final raw in [job.location, job.workDistrict, job.companyAddress]) {
      final regions = _parseRegions(raw);
      if (regions.isNotEmpty) return regions;
    }
    return const {};
  }

  static Set<WorkRegion> _parseRegions(String raw) {
    final address = raw
        .replaceFirst(RegExp(r'^\s*\([^)]*\)\s*'), '')
        .replaceFirst(RegExp(r'^\s*\d{5}\s*'), '')
        .trim();
    final several = JobListSummary.places(address);
    return {
      for (final place in several.isEmpty ? [address] : several)
        ..._regionsNamedBy(place),
    };
  }

  static Set<WorkRegion> _regionsNamedBy(String place) {
    final merged = _mergedCity.firstMatch(place);
    if (merged != null) {
      final district = merged.group(1)!;
      if (district.isEmpty) return {WorkRegion.gwangju, WorkRegion.jeonnam};
      return {
        _gwangjuDistricts.contains(district)
            ? WorkRegion.gwangju
            : WorkRegion.jeonnam,
      };
    }

    for (final entry in _regionAliases.entries) {
      if (entry.value.any(place.startsWith)) return {entry.key};
    }
    return const {};
  }

  /// 광주 and 전남 share a name now, and only the districts tell them apart.
  static final _mergedCity = RegExp(r'^전남광주(?:통합특별시)?\s*([가-힣]*)');
  static const _gwangjuDistricts = {'동구', '서구', '남구', '북구', '광산구'};

  static bool _matchesEmploymentType(
    JobPosting job,
    Set<JobEmploymentType> types,
  ) {
    if (types.isEmpty) return true;

    return types.any((type) {
      return _matchesEmploymentTypeFilter(job, type);
    });
  }

  static bool _matchesEmploymentTypeFilter(
    JobPosting job,
    JobEmploymentType type,
  ) {
    final explicitType = job.employmentType;
    if (explicitType != null && explicitType != JobEmploymentType.unknown) {
      return explicitType == type;
    }

    final text = job.employmentName.replaceAll(' ', '');
    if (text.isEmpty) return false;

    switch (type) {
      case JobEmploymentType.fullTime:
        return text.contains('정규직') || text.contains('기간의정함이없는근로계약');
      case JobEmploymentType.contract:
        return text.contains('계약직') || text.contains('기간의정함이있는근로계약');
      case JobEmploymentType.partTime:
        return text.contains('파트타임') ||
            text.contains('아르바이트') ||
            text.contains('시간제');
      case JobEmploymentType.dispatch:
        return text.contains('파견직') ||
            (text.contains('파견근로') && !text.contains('파견근로비희망'));
      case JobEmploymentType.intern:
        return text.contains('인턴');
      case JobEmploymentType.etc:
        return !_matchesEmploymentTypeFilter(job, JobEmploymentType.fullTime) &&
            !_matchesEmploymentTypeFilter(job, JobEmploymentType.contract) &&
            !_matchesEmploymentTypeFilter(job, JobEmploymentType.partTime) &&
            !_matchesEmploymentTypeFilter(job, JobEmploymentType.dispatch) &&
            !_matchesEmploymentTypeFilter(job, JobEmploymentType.intern);
      case JobEmploymentType.unknown:
        return false;
    }
  }

  static bool _matchesCareer(JobPosting job, JobCareerFilter filter) {
    final newcomers = JobNewcomers.of(job);
    bool asksFor(int atLeast, [int? under]) {
      final career = newcomers.career;
      final otherwise = JobBrief.requirementsOf(job).careerOtherwise;
      final years = [
        for (final match in _careerLength.allMatches(
          '${job.careerDescription} ${career?.length ?? ''} ${otherwise ?? ''}',
        ))
          // "3개월 이상" is less than a year.
          int.parse(match[1] ?? '0'),
      ];
      if (years.isEmpty) {
        // Any length may do.
        return newcomers.isInDoubt ||
            newcomers.takesNewcomers == false ||
            career?.kind == JobCareerKind.experienced ||
            career?.kind == JobCareerKind.both;
      }
      return years.any(
        (years) => years >= atLeast && (under == null || years < under),
      );
    }

    return switch (filter) {
      JobCareerFilter.graduate => newcomers.mayTakeGraduates,
      JobCareerFilter.entry ||
      JobCareerFilter.noPreference => newcomers.mayTakeNewcomers,
      JobCareerFilter.oneToThree => asksFor(0, 3),
      JobCareerFilter.threeToFive => asksFor(3, 5),
      JobCareerFilter.fiveToTen => asksFor(5, 10),
      JobCareerFilter.tenPlus => asksFor(10),
    };
  }

  static final _careerLength = RegExp(
    r'(?<!\d)(?:(\d{1,2})\s*년(?:\s*\d{1,2}\s*개월)?|\d{1,2}\s*개월)',
  );
}

const Map<WorkRegion, List<String>> _regionAliases = {
  WorkRegion.seoul: ['서울', '서울특별시'],
  WorkRegion.busan: ['부산', '부산광역시'],
  WorkRegion.daegu: ['대구', '대구광역시'],
  WorkRegion.incheon: ['인천', '인천광역시'],
  WorkRegion.gwangju: ['광주', '광주광역시'],
  WorkRegion.daejeon: ['대전', '대전광역시'],
  WorkRegion.ulsan: ['울산', '울산광역시'],
  WorkRegion.sejong: ['세종', '세종특별자치시'],
  WorkRegion.gyeonggi: ['경기', '경기도'],
  WorkRegion.gangwon: ['강원', '강원도', '강원특별자치도'],
  WorkRegion.chungbuk: ['충북', '충청북도'],
  WorkRegion.chungnam: ['충남', '충청남도'],
  WorkRegion.jeonbuk: ['전북', '전라북도', '전북특별자치도'],
  WorkRegion.jeonnam: ['전남', '전라남도'],
  WorkRegion.gyeongbuk: ['경북', '경상북도'],
  WorkRegion.gyeongnam: ['경남', '경상남도'],
  WorkRegion.jeju: ['제주', '제주특별자치도'],
};
