import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('JobPosting', () {
    test('parses current job posting response fields', () {
      final job = JobPosting.fromJson({
        'id': 4551,
        'wantedAuthNo': 'KF10932606190005',
        'company': {
          'corpNm': '해운누리한의원',
          'corpAddr': '48110 부산광역시 해운대구 세실로 48',
          'busiCont': '의료보건',
        },
        'jobsNm': '간호조무사(307500)',
        'wantedTitle': '[좌동] 치료실 간호조무사 구인',
        'relJobsNm': '간호조무사',
        'jobCont': '원장단 진료 보조',
        'receiptCloseDt': '20260718',
        'empTpNm': '기간의 정함이 있는 근로계약',
        'collectPsncnt': '1',
        'salTpNm': '연봉23,350,156원 이상 ~ 23,350,156원 이하,',
        'enterTpNm': '관계없음',
        'eduNm': '학력무관',
        'certificate': '간호조무사',
        'workRegion': '(48110) 부산광역시 해운대구 세실로 48',
        'nearLine': '2호선 장산 1번출구 10M',
        'workdayWorkhrCont': '주 4일 근무, 평균근무시간 : 32',
        'fourIns': '국민연금 고용보험 산재보험 의료보험',
        'retirepay': '퇴직금',
        'etcWelfare': '기타(비급여 항목 할인)',
        'dtlRecrContUrl': 'https://www.work24.go.kr/example',
        'keywordList': ['간호', '외래'],
        'isBookmarked': false,
        'createdAt': '2026-06-19T21:02:21.544754',
        'updatedAt': '2026-06-19T21:02:21.544758',
      });

      expect(job.companyName, '해운누리한의원');
      expect(job.companyAddress, '48110 부산광역시 해운대구 세실로 48');
      expect(job.title, '[좌동] 치료실 간호조무사 구인');
      expect(job.jobCategory, '간호조무사(307500)');
      expect(job.employmentTypeText, '기간의 정함이 있는 근로계약');
      expect(job.educationText, '학력무관');
      expect(job.salaryText, '연봉23,350,156원 이상 ~ 23,350,156원 이하');
      expect(job.locationText, '(48110) 부산광역시 해운대구 세실로 48');
      expect(job.postingUrl, 'https://www.work24.go.kr/example');
      expect(job.keywordList, ['간호', '외래']);
      expect(job.etcWelfare, '기타(비급여 항목 할인)');
    });

    test('keeps normalized work region enum fallback for list responses', () {
      final job = JobPosting.fromJson({
        'id': 1,
        'title': '간호사 모집',
        'companyName': '테스트병원',
        'workRegion': 'BUSAN',
        'workDistrict': '해운대구',
        'isBookmarked': false,
      });

      expect(job.location, isEmpty);
      expect(job.locationText, '부산 해운대구');
      expect(job.mapSearchAddress, '부산 해운대구');
    });

    test('falls back to alias fields when normalized fields are blank', () {
      final job = JobPosting.fromJson({
        'id': 2,
        'title': '',
        'wantedTitle': '요양병원 간호사 모집',
        'companyName': '',
        'company': {'corpNm': '듀잇병원'},
        'jobCategory': '',
        'jobsNm': '간호사(304000)',
        'location': '',
        'workRegion': '(12345) 서울특별시 강남구',
        'isBookmarked': false,
      });

      expect(job.title, '요양병원 간호사 모집');
      expect(job.companyName, '듀잇병원');
      expect(job.jobCategory, '간호사(304000)');
      expect(job.locationText, '(12345) 서울특별시 강남구');
    });

    test('decodes html entities in title fields', () {
      final listJob = JobPosting.fromJson({
        'id': 5,
        'title': '&lt;간호사&gt; 채용 &amp; 교육 담당자',
        'isBookmarked': false,
      });
      final detailJob = JobPosting.fromJson({
        'id': 6,
        'title': '',
        'wantedTitle': '&#X5B;서울&#93; 병동 간호사 &quot;상시&quot; 모집',
        'isBookmarked': false,
      });

      expect(listJob.title, '<간호사> 채용 & 교육 담당자');
      expect(detailJob.title, '[서울] 병동 간호사 "상시" 모집');
    });

    test('decodes html entities in the duties', () {
      final job = JobPosting.fromJson({
        'id': 9,
        'jobCont': '&lt;병동&gt;\r\n- 투약 &amp; 처치',
        'isBookmarked': false,
      });

      expect(job.jobCont, '<병동>\r\n- 투약 & 처치');
    });

    test('reads how many people the company employs', () {
      int? employees(Map<String, Object?> json) =>
          JobPosting.fromJson({'id': 10, 'isBookmarked': false, ...json})
              .companyEmployeeCount;

      expect(
        employees({
          'company': {'corpNm': '듀잇병원', 'totPsncnt': 144},
        }),
        144,
      );
      expect(employees({'companyEmployeeCount': 57}), 57);
      // A hospital registered with the count of the group that owns it.
      expect(employees({'companyEmployeeCount': 19760}), isNull);
      // Work24 has a zero for companies that did not say.
      expect(
        employees({
          'company': {'corpNm': '듀잇병원', 'totPsncnt': 0},
        }),
        isNull,
      );
      expect(employees({}), isNull);
    });

    test('strips leading postal code from map search address', () {
      final job = JobPosting.fromJson({
        'id': 12,
        'location': '(41771) 대구광역시 서구 국채보상로 170',
        'isBookmarked': false,
      });

      expect(job.locationText, '(41771) 대구광역시 서구 국채보상로 170');
      expect(job.mapSearchAddress, '대구광역시 서구 국채보상로 170');
    });

    test('uses mobile Work24 detail URL for external posting link', () {
      final job = JobPosting.fromJson({
        'id': 7,
        'wantedAuthNo': 'K150012607090001',
        'dtlRecrContUrl': 'https://www.work24.go.kr/wk/a/b/1570/empDetailView.do?wantedAuthNo=K150012607090001',
        'isBookmarked': false,
      });

      expect(
        job.externalPostingUrl,
        'https://m.work24.go.kr/wk/a/b/1500/empDetailAuthView.do?infoTypeCd=VALIDATION&infoTypeGroup=tb_workinfoworknet&wantedAuthNo=K150012607090001',
      );
    });

    test('extracts Work24 auth number from posting URL fallback', () {
      final job = JobPosting.fromJson({
        'id': 8,
        'wantedAuthNo': '',
        'dtlRecrContUrl': 'https://www.work24.go.kr/wk/a/b/1570/empDetailView.do?wantedAuthNo=K180022607080038',
        'isBookmarked': false,
      });

      expect(
        job.externalPostingUrl,
        'https://m.work24.go.kr/wk/a/b/1500/empDetailAuthView.do?infoTypeCd=VALIDATION&infoTypeGroup=tb_workinfoworknet&wantedAuthNo=K180022607080038',
      );
    });

    test('does not treat lookalike Work24 host as Work24', () {
      final job = JobPosting(
        id: 9,
        sourceType: JobSourceType.saramin,
        postingUrl: 'https://notwork24.go.kr/wk/a/b/1570/empDetailView.do?wantedAuthNo=K150012607090001',
      );

      expect(job.externalPostingUrl, job.postingUrl);
    });

    test('blocks unsupported external posting URL schemes', () {
      final job = JobPosting(
        id: 10,
        sourceType: JobSourceType.saramin,
        postingUrl: 'intent://job-detail#Intent;scheme=https;end',
      );

      expect(job.externalPostingUrl, isEmpty);
      expect(job.externalPostingUri, isNull);
    });

    test('blocks web posting URLs without a host', () {
      final job = JobPosting(
        id: 11,
        sourceType: JobSourceType.saramin,
        postingUrl: 'https:example.com/job-detail',
      );

      expect(job.externalPostingUrl, isEmpty);
      expect(job.externalPostingUri, isNull);
    });

    test('keeps non-Work24 external posting URL unchanged', () {
      const url = 'https://www.saramin.co.kr/zf_user/jobs/relay/view?rec_idx=1';
      final job = JobPosting(
        id: 8,
        sourceType: JobSourceType.saramin,
        postingUrl: url,
      );

      expect(job.externalPostingUrl, url);
    });

    test('trims company and posting names from responses', () {
      final job = JobPosting.fromJson({
        'id': 5,
        'title': '  공고 이름  ',
        'companyName': '  회사 이름  ',
        'isBookmarked': false,
      });

      expect(job.companyName, '회사 이름');
      expect(job.title, '공고 이름');
    });

    test('reads a calendar posting with its company at the top level', () {
      final job = JobPosting.fromJson({
        'id': 7030,
        'wantedTitle': '병동 간호사 선생님 구합니다.',
        'corpNm': ' 여기 한방병원 ',
        'sourceType': 'WORK24',
        'receiptCloseDt': '20261211',
        'postedAt': '2026-10-12T00:00:00',
        'expiresAt': '2026-12-11T00:00:00',
        'isBookmarked': true,
      });

      expect(job.title, '병동 간호사 선생님 구합니다.');
      expect(job.companyName, '여기 한방병원');
      expect(job.postedAt, DateTime(2026, 10, 12));
      expect(job.expiresAt, DateTime(2026, 12, 11));
      expect(job.isBookmarked, isTrue);
    });

    test('reads JOB-ALIO postings as their own source', () {
      final job = JobPosting.fromJson({
        'id': 8236,
        'wantedAuthNo': 'ALIO-307980',
        'sourceType': 'ALIO',
        'dtlRecrContUrl': 'https://job.alio.go.kr/recruitview.do?idx=307980',
        'isBookmarked': false,
      });

      expect(job.sourceType, JobSourceType.alio);
      expect(job.sourceType.displayName, '잡알리오');
      expect(
        job.externalPostingUri.toString(),
        'https://job.alio.go.kr/recruitview.do?idx=307980',
      );
      expect(job.toJson()['sourceType'], 'ALIO');
      expect(job.showsWantedAuthNo, isFalse);
      expect(
        JobPosting(id: 1, sourceType: JobSourceType.work24).showsWantedAuthNo,
        isTrue,
      );
    });

    test('reads postings from hospitals\' own pages as their own source', () {
      final job = JobPosting.fromJson({
        'id': 8300,
        'sourceType': 'HOSPITAL',
        'dtlRecrContUrl': 'https://example.com/recruit/1',
        'isBookmarked': false,
      });

      expect(job.sourceType, JobSourceType.hospital);
      expect(
        job.externalPostingUri.toString(),
        'https://example.com/recruit/1',
      );
      expect(job.showsWantedAuthNo, isFalse);
      expect(job.toJson()['sourceType'], 'HOSPITAL');
    });

    test('leaves an unrecognised source unnamed', () {
      final job = JobPosting.fromJson({
        'id': 1,
        'sourceType': 'NEW_SOURCE',
        'isBookmarked': false,
      });

      expect(job.sourceType, JobSourceType.unknown);
      expect(job.sourceType.displayName, isEmpty);
    });

    test('distinguishes ongoing close text from on-hire close text', () {
      final ongoingJob = JobPosting.fromJson({
        'id': 3,
        'receiptCloseDt': '상시채용',
        'isBookmarked': false,
      });
      final onHireJob = JobPosting.fromJson({
        'id': 4,
        'receiptCloseDt': '채용시까지',
        'isBookmarked': false,
      });

      // A posting that says neither is not said to be open all year.
      const silent = JobPosting(id: 5);
      expect(silent.closeLabel, '마감일 미등록');
      expect(silent.closing, JobCloseType.unknown);
      expect(
        const JobPosting(id: 6, receiptCloseDt: '채용 시까지').closing,
        JobCloseType.onHire,
      );

      expect(ongoingJob.closeLabel, '상시채용');
      expect(ongoingJob.closing, JobCloseType.ongoing);
      expect(onHireJob.closeLabel, '채용시 마감');
      expect(onHireJob.closing, JobCloseType.onHire);
    });
  });

  test('the days that follow come through and back', () {
    final job = JobPosting.fromJson({
      'id': 42,
      'companyName': '가나대학교병원',
      'title': '2027년 신규 간호사 채용',
      'applicationStartOn': '2026-12-21',
      'checkedAt': '2026-12-28T10:30:00',
      'selectionSchedule': {
        'documentResultOn': '2027-01-08',
        'interviewOn': '2027-01-14',
        'interviewUntil': '2027-01-15',
        'finalResultOn': null,
      },
    });
    expect(job.applicationStartOn, DateTime(2026, 12, 21));
    expect(job.checkedAt, DateTime(2026, 12, 28, 10, 30));
    expect(
      job.selectionSchedule![SelectionStep.interview],
      SelectionDays(DateTime.utc(2027, 1, 14), DateTime.utc(2027, 1, 15)),
    );
    expect(job.selectionSchedule![SelectionStep.finalResult], isNull);
    expect(JobPosting.fromJson(job.toJson()), job);
    expect(JobPosting.fromJson({'id': 42}).selectionSchedule, isNull);
  });

  test('a posting open in several regions has no one address', () {
    final several = JobPosting.fromJson({'id': 1, 'workRegion': '서울, 부산, 경기'});
    expect(several.workplaces, ['서울', '부산', '경기']);
    expect(several.mapSearchAddress, isEmpty);

    const one = JobPosting(id: 2, location: '(12345) 경기도 여주시 듀잇로 1, 2층');
    expect(one.workplaces, isEmpty);
    expect(one.mapSearchAddress, '경기도 여주시 듀잇로 1, 2층');
  });

  test('a phone number loses the zeros that stand for no area code', () {
    String? phone(String raw) =>
        JobPosting(id: 1, contactTelno: raw).contactTelnoText;
    expect(phone('0000-1544-0000'), '1544-0000');
    expect(phone('02-000-0000'), '02-000-0000');
    expect(phone('0000-'), '0000-');
    expect(phone(''), isNull);
  });

  test('the day a hospital page was first read is not when it was posted', () {
    bool isFirstSeen(
      JobSourceType source,
      DateTime? posted,
      DateTime? created,
    ) => JobPosting(
      id: 1,
      sourceType: source,
      postedAt: posted,
      createdAt: created,
    ).isPostedAtFirstSeen;
    final read = DateTime(2026, 12, 20, 9);

    expect(
      isFirstSeen(JobSourceType.hospital, DateTime(2026, 12, 20), read),
      isTrue,
    );
    expect(
      isFirstSeen(JobSourceType.hospital, DateTime(2026, 12, 19), read),
      isTrue,
    );
    expect(
      isFirstSeen(JobSourceType.hospital, DateTime(2026, 11, 2), read),
      isFalse,
    );
    expect(
      isFirstSeen(JobSourceType.work24, DateTime(2026, 12, 20), read),
      isFalse,
    );
    expect(isFirstSeen(JobSourceType.hospital, null, read), isFalse);
    expect(isFirstSeen(JobSourceType.hospital, read, null), isFalse);
  });

  group('deadlines follow the Korean date on any device', () {
    // 2026-12-01 03:00 in Korea is still 2026-11-30 on a US Pacific device.
    final earlyMorningInKorea = DateTime.utc(2026, 11, 30, 18);
    setUp(() => JobPostingX.clock = () => earlyMorningInKorea);
    tearDown(() => JobPostingX.clock = DateTime.now);

    test('a receipt date of yesterday in Korea is closed', () {
      const job = JobPosting(id: 1, receiptCloseDt: '20261130');
      expect(job.closeLabel, '마감');
      expect(job.isClosed, isTrue);
    });

    test('a receipt date of today in Korea is D-Day', () {
      const job = JobPosting(id: 1, receiptCloseDt: '2026-12-01');
      expect(job.closeLabel, 'D-Day');
      expect(job.isClosed, isFalse);
    });

    test('an expiry instant counts by its Korean date', () {
      final job = JobPosting(
        id: 1,
        closeType: JobCloseType.fixed,
        expiresAt: DateTime.parse('2026-12-02T00:30:00+09:00'),
      );
      expect(job.closeLabel, 'D - 01');
      expect(job.isClosed, isFalse);
    });

    test('the days left are counted only to a date', () {
      const dated = JobPosting(id: 1, receiptCloseDt: '20261203');
      expect(dated.closing, JobCloseType.fixed);
      expect(dated.daysLeft, 2);

      // What the posting says goes before the type the server made of it.
      const onHire = JobPosting(
        id: 2,
        receiptCloseDt: '채용시까지',
        closeType: JobCloseType.fixed,
      );
      expect(onHire.closing, JobCloseType.onHire);
      expect(onHire.daysLeft, isNull);

      final typed = JobPosting(id: 3, expiresAt: DateTime(2026, 12));
      expect(typed.closing, JobCloseType.fixed);
      expect(typed.daysLeft, 0);

      // Nothing says when it closes, so it is not taken for year-round.
      const silent = JobPosting(id: 4);
      expect(silent.closing, JobCloseType.unknown);
      expect(silent.daysLeft, isNull);
    });
  });
}
