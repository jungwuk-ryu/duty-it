import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/services/job_filter/job_filter_matcher.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('JobFilterMatcher', () {
    test('requires local filtering only for filters not backed by server', () {
      const serverBackedFilter = JobFilter(
        workRegions: {WorkRegion.seoul},
        employmentTypes: {JobEmploymentType.fullTime},
      );
      const localOnlyFilter = JobFilter(
        careerFilters: {JobCareerFilter.fiveToTen},
      );
      const hiddenClosedFilter = JobFilter(showClosed: false);

      expect(
        JobFilterMatcher.requiresLocalFiltering(serverBackedFilter),
        isFalse,
      );
      expect(JobFilterMatcher.requiresLocalFiltering(localOnlyFilter), isTrue);
      expect(
        JobFilterMatcher.requiresLocalFiltering(hiddenClosedFilter),
        isTrue,
      );
    });

    test('keeps only the chosen kinds of employer', () {
      JobPosting posting(String company, {String industry = ''}) =>
          JobPosting.fromJson({
            'id': 1,
            'wantedTitle': '간호사 모집',
            'company': {'corpNm': company, 'indTpCdNm': industry},
          });
      const hospitals = JobFilter(
        facilityTypes: {FacilityType.hospital, FacilityType.careHospital},
      );

      expect(JobFilterMatcher.requiresLocalFiltering(hospitals), isTrue);
      expect(
        JobFilterMatcher.localOnlyFilter(hospitals).facilityTypes,
        hospitals.facilityTypes,
      );
      for (final (job, isKept) in [
        (posting('무지개병원'), true),
        (posting('온요양병원'), true),
        (posting('의료법인 성심의료재단', industry: '종합 병원'), true),
        (posting('고래요양원'), false),
        (posting('석계아이엔디(주)'), false),
      ]) {
        expect(
          JobFilterMatcher.matches(job, hospitals),
          isKept,
          reason: job.companyName,
        );
      }
    });

    test('localOnlyFilter strips server-backed filters', () {
      const filter = JobFilter(
        workRegions: {WorkRegion.seoul},
        employmentTypes: {JobEmploymentType.fullTime},
        careerFilters: {JobCareerFilter.entry},
        showClosed: false,
      );

      final localFilter = JobFilterMatcher.localOnlyFilter(filter);

      expect(localFilter.workRegions, isEmpty);
      expect(localFilter.employmentTypes, isEmpty);
      expect(localFilter.careerFilters, {JobCareerFilter.entry});
      expect(localFilter.showClosed, isFalse);
    });

    test('matches Work24 address strings that start with postal code', () {
      final job = JobPosting.fromJson({
        'id': 1,
        'workRegion': '(37560)  경상북도 포항시 북구 흥해읍 선린대길 30',
      });

      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(workRegions: {WorkRegion.gyeongbuk}),
        ),
        isTrue,
      );
      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(workRegions: {WorkRegion.seoul}),
        ),
        isFalse,
      );
    });

    test('matches long-form metropolitan city names', () {
      final job = JobPosting.fromJson({
        'id': 2,
        'workRegion': '(07516) 서울특별시 강서구 양천로 31',
      });

      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(workRegions: {WorkRegion.seoul}),
        ),
        isTrue,
      );
    });

    test('tells 광주 from 전남 in the city they became', () {
      Set<WorkRegion> regionsOf(String place) {
        final job = JobPosting.fromJson({'id': 1, 'workRegion': place});
        return {
          for (final region in WorkRegion.values)
            if (JobFilterMatcher.matches(job, JobFilter(workRegions: {region})))
              region,
        };
      }

      const gwangju = {WorkRegion.gwangju};
      const jeonnam = {WorkRegion.jeonnam};
      expect(regionsOf('(61600)  전남광주통합특별시 남구 한빛로 1'), gwangju);
      expect(regionsOf('전남광주통합특별시 광산구 한빛로 2, 2층'), gwangju);
      expect(regionsOf('(58600)  전남광주통합특별시 목포시 한빛로 3'), jeonnam);
      expect(regionsOf('전남광주통합특별시 화순군 화순읍'), jeonnam);
      // Nothing says which of the two.
      expect(regionsOf('전남광주'), {...gwangju, ...jeonnam});
      expect(regionsOf('광주광역시 남구 한빛로 1'), gwangju);
      expect(regionsOf('전라남도 목포시 한빛로 3'), jeonnam);
      // 광주 in 경기 is another.
      expect(regionsOf('경기도 광주시 한빛로 4'), {WorkRegion.gyeonggi});
    });

    test('a posting open in several regions is in each of them', () {
      final job = JobPosting.fromJson({
        'id': 1,
        'workRegion': '서울, 부산, 전남광주, 경남',
      });
      for (final region in WorkRegion.values) {
        expect(
          JobFilterMatcher.matches(job, JobFilter(workRegions: {region})),
          const {
            WorkRegion.seoul,
            WorkRegion.busan,
            WorkRegion.gwangju,
            WorkRegion.jeonnam,
            WorkRegion.gyeongnam,
          }.contains(region),
          reason: region.name,
        );
      }
    });

    test('uses normalized region enums when the server sends them', () {
      final job = JobPosting.fromJson({
        'id': 3,
        'workRegion': 'BUSAN',
        'workDistrict': '해운대구',
      });

      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(workRegions: {WorkRegion.busan}),
        ),
        isTrue,
      );
    });

    test('keeps existing career filtering behavior', () {
      final job = JobPosting.fromJson({'id': 4, 'enterTpNm': '경력 (최소5년) 필수'});

      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(careerFilters: {JobCareerFilter.fiveToTen}),
        ),
        isTrue,
      );
      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(careerFilters: {JobCareerFilter.oneToThree}),
        ),
        isFalse,
      );
    });

    group('a nurse looking for a first job', () {
      bool shows(JobPosting job, JobCareerFilter career) =>
          JobFilterMatcher.matches(job, JobFilter(careerFilters: {career}));

      setUp(() => JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 4));
      tearDown(() => JobPostingX.clock = DateTime.now);

      test('sees all that does not turn them away', () {
        for (final (career, title, forGraduates, forNewcomers) in [
          ('신입', '병동 간호사', true, true),
          ('관계없음', '병동 간호사', true, true),
          ('신입, 경력', '병동 간호사', true, true),
          ('경력 (최소1년) 우대', '병동 간호사', true, true),
          // Hospitals often leave it out.
          ('', '병동 간호사', true, true),
          ('경력 (최소3년)', '병동 간호사', false, false),
          ('', '경력 간호사 모집', false, false),
          ('신입', '2025년 신규간호사(졸업예정자) 모집', false, false),
        ]) {
          final job = JobPosting(
            id: 7,
            title: title,
            careerDescription: career,
          );
          final reason = '$career $title';
          expect(
            shows(job, JobCareerFilter.graduate),
            forGraduates,
            reason: reason,
          );
          expect(
            shows(job, JobCareerFilter.entry),
            forNewcomers,
            reason: reason,
          );
        }
      });

      test('is told apart by the licence', () {
        const licensed = JobPosting(
          id: 8,
          title: '병동 간호사',
          careerDescription: '관계없음',
          certificate: '간호사 (졸업예정자 제외)',
        );
        expect(shows(licensed, JobCareerFilter.graduate), isFalse);
        expect(shows(licensed, JobCareerFilter.entry), isTrue);
      });
    });

    test('takes the experience wherever the posting names it', () {
      const inTerms = JobPosting(
        id: 9,
        title: '투석실 간호사',
        careerDescription: '경력',
        certificate: '간호사 면허증, 투석 경력 2년 이상',
      );
      const unsaid = JobPosting(
        id: 10,
        title: '투석실 간호사',
        careerDescription: '경력',
      );
      const both = JobPosting(
        id: 11,
        title: '투석실 간호사',
        careerDescription: '신입, 경력',
      );
      const months = JobPosting(
        id: 12,
        title: '투석실 간호사',
        careerDescription: '경력 (최소6개월) 필수',
      );
      const otherwise = JobPosting(
        id: 13,
        title: '투석실 간호사',
        careerDescription: '경력 (최소3년) 우대',
        jobCont: '투석실 경력 5년 이상',
      );
      const newcomers = JobPosting(
        id: 14,
        title: '투석실 간호사',
        careerDescription: '관계없음',
      );
      for (final (job, career, isKept) in [
        (inTerms, JobCareerFilter.oneToThree, true),
        (inTerms, JobCareerFilter.fiveToTen, false),
        // Any length may do.
        (unsaid, JobCareerFilter.oneToThree, true),
        (unsaid, JobCareerFilter.tenPlus, true),
        (both, JobCareerFilter.oneToThree, true),
        (both, JobCareerFilter.tenPlus, true),
        // Less than a year is not nothing.
        (months, JobCareerFilter.oneToThree, true),
        (months, JobCareerFilter.threeToFive, false),
        // It says two lengths.
        (otherwise, JobCareerFilter.oneToThree, false),
        (otherwise, JobCareerFilter.threeToFive, true),
        (otherwise, JobCareerFilter.fiveToTen, true),
        (newcomers, JobCareerFilter.oneToThree, false),
      ]) {
        expect(
          JobFilterMatcher.matches(job, JobFilter(careerFilters: {career})),
          isKept,
          reason: '${job.id} ${career.name}',
        );
      }
    });

    test('keeps to the shifts someone would work', () {
      const noNights = JobFilter(shifts: {ShiftTime.day, ShiftTime.evening});
      expect(JobFilterMatcher.requiresLocalFiltering(noNights), isTrue);
      expect(
        JobFilterMatcher.localOnlyFilter(noNights).shifts,
        noNights.shifts,
      );
      for (final (title, hours, isKept) in [
        ('3교대 간호사', '', false),
        ('외래 간호사', '09:00~18:00, 주 5일 근무', true),
        ('데이·이브닝 전담 간호사', '', true),
        ('나이트 전담 간호사', '', false),
        // Nobody can tell, so it cannot be promised.
        ('병동 간호사', '', false),
      ]) {
        expect(
          JobFilterMatcher.matches(
            JobPosting(id: 11, title: title, workdayWorkhrCont: hours),
            noNights,
          ),
          isKept,
          reason: title,
        );
      }
    });

    test('a shift is left out, and let back in', () {
      const everything = JobFilter();
      expect(ShiftTime.values.every(everything.allowsShift), isTrue);

      final noNights = everything.togglingShift(ShiftTime.night);
      expect(noNights.shifts, {ShiftTime.day, ShiftTime.evening});
      expect(noNights.togglingShift(ShiftTime.night), everything);

      final daysOnly = noNights.togglingShift(ShiftTime.evening);
      expect(daysOnly.shifts, {ShiftTime.day});
      expect(daysOnly.togglingShift(ShiftTime.day), everything);
    });

    test('matches Work24 full-time employment descriptions', () {
      final job = JobPosting.fromJson({
        'id': 5,
        'empTpNm': '기간의 정함이 없는 근로계약/ 파견근로 비희망/ 대체인력채용 비희망',
      });

      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(employmentTypes: {JobEmploymentType.fullTime}),
        ),
        isTrue,
      );
      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(employmentTypes: {JobEmploymentType.contract}),
        ),
        isFalse,
      );
    });

    test('matches Work24 contract employment descriptions', () {
      final job = JobPosting.fromJson({
        'id': 6,
        'empTpNm': '기간의 정함이 있는 근로계약12 개월/ 계약기간 만료 후 상용직전환검토',
      });

      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(employmentTypes: {JobEmploymentType.contract}),
        ),
        isTrue,
      );
      expect(
        JobFilterMatcher.matches(
          job,
          const JobFilter(employmentTypes: {JobEmploymentType.fullTime}),
        ),
        isFalse,
      );
    });
  });
}
