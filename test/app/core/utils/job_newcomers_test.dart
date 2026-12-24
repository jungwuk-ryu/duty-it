import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_label.dart';
import 'package:duty_it/app/core/utils/job_newcomers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 4));
  tearDown(() => JobPostingX.clock = DateTime.now);

  JobNewcomers read({
    String title = '병동 간호사 모집',
    String career = '',
    String terms = '',
    String duties = '',
    String jobs = '',
  }) => JobNewcomers.of(
    JobPosting(
      id: 1,
      title: title,
      careerDescription: career,
      certificate: terms,
      jobCont: duties,
      relJobsNm: jobs,
    ),
  );

  test('the class looking for its first job changes in March', () {
    expect(JobNewcomers.currentClass, 2027);
    JobPostingX.clock = () => DateTime.utc(2027, 2, 28, 14);
    expect(JobNewcomers.currentClass, 2027);
    // Already March in Korea.
    JobPostingX.clock = () => DateTime.utc(2027, 2, 28, 16);
    expect(JobNewcomers.currentClass, 2028);
  });

  group('students about to graduate', () {
    test('can apply where the posting says so', () {
      for (final (terms, classOf) in [
        ('간호학과 2027년 2월 졸업예정자, 임용 결격사유가 없는 자', 2027),
        ('2027년 간호대학 졸업(예정)자 또는 간호사 면허 소지자', 2027),
        ('2027년도 간호(학)과 졸업 예정자', 2027),
        ('간호사 면허 소지자 또는 2027년 간호사 국가시험 응시대상자', 2027),
        ('간호사 면허 소지자 또는 취득 예정자', null),
        ('간호부: 간호학과 졸업예정자 및 동등 학력 이상 소지자', null),
      ]) {
        final posting = read(career: '신입', terms: terms);
        expect(posting.takesGraduates, isTrue, reason: terms);
        expect(posting.classOf, classOf, reason: terms);
        expect(posting.mayTakeGraduates, isTrue, reason: terms);
      }
      expect(
        read(duties: '자격요건\n- 학력 : 초대졸이상 (졸업예정자 가능)').takesGraduates,
        isTrue,
      );
    });

    test('cannot where it turns them away', () {
      for (final duties in [
        '관련 전공 졸업자(졸업예정자는 제외)/ 간호사 자격증 소지자',
        '수술실: 경력무관(신규간호사 지원 가능, 졸업예정자 제외)',
        '간호사 면허증 소지자 (2026년 졸업예정자 지원 불가)',
        '졸업예정자 응시 불가',
        '2027년 졸업예정자(2027. 2.)는 지원 불가',
        '졸업예정자는 지원할 수 없습니다.',
        '졸업(예정)자의 경우 서류를 받지 않습니다',
        '졸업예정자 지원 제한',
        '졸업예정자는 채용하지 않습니다',
        '지원 제외 대상: 휴학생, 졸업예정자',
      ]) {
        final posting = read(career: '관계없음', duties: duties);
        expect(posting.takesGraduates, isFalse, reason: duties);
        expect(posting.mayTakeGraduates, isFalse, reason: duties);
        expect(posting.mayTakeNewcomers, isTrue, reason: duties);
      }
    });

    test('can where only something else is ruled out', () {
      for (final duties in [
        '졸업예정자는 국시 불합격 시 입사 불가',
        '졸업예정자 외 지원 불가',
        '졸업예정자 지원 가능(합격자 발표 후 포기 불가)',
        '졸업예정자, 결격사유가 없는 자',
        '졸업예정자 지원에 제한 없음',
        '간호사 (간호조무사 지원 불가), 졸업예정자 가능',
      ]) {
        final posting = read(career: '신입', duties: duties);
        expect(posting.takesGraduates, isTrue, reason: duties);
      }
    });

    test('are not who the papers or another job are for', () {
      for (final terms in [
        '이력서, 졸업(예정)증명서, 성적증명서',
        '졸업 예정 증명서 1부',
        '보건학, 행정학 학사학위 소지자(졸업예정자 포함)',
        '간호학, 통계학 석사학위 이상 취득자(졸업예정자 포함)',
        '자동차운전면허 취득 예정자',
      ]) {
        expect(read(terms: terms).takesGraduates, isNull, reason: terms);
      }
    });

    test('ask the hospital when it says both', () {
      final posting = read(
        career: '신입',
        terms: '졸업예정자 지원 가능',
        duties: '졸업예정자 제외',
      );
      expect(posting.takesGraduates, isNull);
      expect(posting.isInDoubt, isTrue);
    });
  });

  test('a recruitment of new nurses is told from other new hiring', () {
    for (final (title, classOf) in [
      ('2027년도 신규(공채) 간호사 모집공고', 2027),
      ('[간호국]27년 신규 간호사 채용 공고 안내', 2027),
      ('[한빛병원] 2027학년도 간호국 정규직(신입) 간호사 채용', 2027),
      ('2027 년도 병동,응급실 , 신규 , 경력직간호사 모집 합니다.', 2027),
      ('2026 무지개병원 신규/경력 간호사 상시모집', 2026),
      ('2024년 신규(경력)간호사 모집', 2024),
      ('신규간호사 및 경력간호사 모집', null),
      ('신규 & 경력 간호사 모집합니다', null),
      ('2027년 졸업예정 신규간호사 모집공고', 2027),
    ]) {
      final posting = read(title: title);
      expect(posting.isRecruitment, isTrue, reason: title);
      expect(posting.classOf, classOf, reason: title);
      expect(posting.takesNewcomers, isTrue, reason: title);
    }
    for (final title in [
      '외과 진료지원간호사 - 2026년 신규직원(임시직) 모집',
      '정규직 간호사(병동) 신규채용 공고',
      '간호사 선생님을 구인합니다.(웨이팅 신규간호사 가능)',
      '신규 간호조무사 모집',
      '병동 간호사 모집',
    ]) {
      expect(read(title: title).isRecruitment, isFalse, reason: title);
    }
    // Some postings only name it among the jobs.
    expect(read(jobs: '신규간호사(병동), 신규간호사(수술실)').isRecruitment, isTrue);
  });

  test('the later of two years is the class', () {
    // Put up in one year for those who graduate in the next.
    final early = read(
      title: '2026년 하반기 신규간호사 모집',
      terms: '2027년 2월 간호학과 졸업예정자',
    );
    expect(early.classOf, 2027);
    expect(early.isPast, isFalse);
    expect(early.mayTakeGraduates, isTrue);

    // Its terms were copied from last year's.
    final copied = read(title: '2027년도 신규간호사 모집', terms: '2026년 2월 간호학과 졸업예정자');
    expect(copied.classOf, 2027);
    expect(copied.mayTakeGraduates, isTrue);
  });

  test('a year that is no class is not taken for one', () {
    expect(read(title: '경력 15년 이상 신규 간호사 교육 담당').classOf, isNull);
    expect(read(title: '25년도 인증 통과 병원 전담 간호사').classOf, isNull);
  });

  group('a recruitment that has gone by', () {
    test('is for a class that has started working', () {
      final posting = read(title: '2025년 신규간호사(졸업예정자) 모집', career: '신입');
      expect(posting.isPast, isTrue);
      expect(posting.mayTakeGraduates, isFalse);
      expect(posting.mayTakeNewcomers, isFalse);
      // This year's class graduated in spring, and the next one is wanted.
      expect(read(title: '2026년 신규간호사(졸업예정자) 모집').isPast, isTrue);
    });

    test('is not one that hires all through this year', () {
      final posting = read(title: '2026년 신규 간호사 및 경력직 간호사 모집');
      expect(posting.isPast, isFalse);
      expect(posting.mayTakeGraduates, isTrue);
    });

    test('may still take nurses with a licence', () {
      final posting = read(
        title: '2024년 신규(경력)간호사 모집',
        career: '신입, 경력',
        terms: '2024년도 간호(학)과 졸업예정자 및 간호사 면허 소지자',
      );
      expect(posting.isPast, isTrue);
      expect(posting.mayTakeGraduates, isFalse);
      expect(posting.mayTakeNewcomers, isTrue);
    });
  });

  test('experience that is registered one way and titled another is asked', () {
    final posting = read(title: '중환자실 경력직 간호사 구인', career: '경력 (최소3년) 우대');
    expect(posting.isInDoubt, isTrue);
    expect(posting.takesNewcomers, isNull);
    // Nothing turns a new nurse away for sure.
    expect(posting.mayTakeNewcomers, isTrue);
    expect(posting.label, ('경력 조건 확인 필요', JobLabelTone.unsure));

    expect(read(title: '경력 간호사 모집').takesNewcomers, isFalse);
    expect(read(title: '경력단절 간호사 환영').takesNewcomers, isNull);
  });

  test('who can apply is said in a few words', () {
    for (final (posting, label) in [
      (
        read(title: '2027년 신규간호사 모집', terms: '2027년 간호학과 졸업예정자'),
        ('2027년 졸업 예정자', JobLabelTone.open),
      ),
      (read(terms: '간호학과 졸업예정자'), ('졸업 예정자 가능', JobLabelTone.open)),
      (read(title: '2027년도 신규 간호사 모집'), ('2027년 신규 채용', JobLabelTone.open)),
      (read(title: '2024년 신규간호사 모집'), ('2024년 신규 채용', JobLabelTone.plain)),
      (read(career: '관계없음'), ('경력무관', JobLabelTone.plain)),
      (read(career: '신입, 경력'), ('신입·경력', JobLabelTone.plain)),
      (read(career: '경력 (최소3년)'), ('경력 3년 이상', JobLabelTone.plain)),
      (read(title: '신규 간호사 모집'), ('신규', JobLabelTone.plain)),
      (read(), ('경력 조건 미등록', JobLabelTone.missing)),
    ]) {
      expect(posting.label, label);
    }
  });
}
