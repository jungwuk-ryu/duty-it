import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_brief.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const posting = JobPosting(
    id: 1,
    title: '병동 간호사 모집',
    salaryDescription: '월급 300만원 이상 ~ 320만원 이하',
    workdayWorkhrCont: '09:00~18:00, 주 5일 근무, 평균근무시간 : 40',
    employmentName: '기간의 정함이 없는 근로계약',
    receiptCloseDt: '채용시까지',
  );

  test('a posting that answers everything leaves nothing to ask', () {
    final brief = JobBrief.of(posting);
    expect(brief.toAsk, isEmpty);
    expect(brief.isBare, isFalse);
  });

  test('what the posting leaves out is what to ask', () {
    expect(JobBrief.of(const JobPosting(id: 2, title: '간호사 모집')).toAsk, [
      '급여 금액',
      '근무 시간',
      '고용 형태',
      '마감일',
    ]);
    for (final words in ['회사 내규에 따름', '일반직 6급', '나이트 수당 1개당 9만원']) {
      final brief = JobBrief.of(posting.copyWith(salaryDescription: words));
      expect(brief.payText, words);
      expect(brief.toAsk, ['급여 금액'], reason: words);
    }
  });

  test('a job on shifts has its days off and nights to ask about', () {
    const shifts = 'D 07:00~15:00, E 14:00~22:00, N 21:30~07:30';
    List<String> asks(String hours) =>
        JobBrief.of(posting.copyWith(workdayWorkhrCont: hours)).toAsk;
    expect(asks(shifts), ['한 달 오프와 나이트 개수']);
    expect(asks('$shifts, 월 9개 OFF'), ['한 달 나이트 개수']);
    expect(asks('$shifts, 나이트 6개'), ['한 달 오프 개수']);
    expect(asks('$shifts, 월 9개 OFF, 나이트 6개'), isEmpty);
    // Told, if in no one number.
    expect(asks('$shifts, OFF 토·일·공휴일 개수'), ['한 달 나이트 개수']);
    expect(asks('$shifts, 1~3년차 N6개, 4년차 이상 N5개'), ['한 달 오프 개수']);
  });

  test('days off and nights are found wherever they are told', () {
    final brief = JobBrief.of(
      posting.copyWith(
        workdayWorkhrCont: 'D 07:00~15:00, E 14:00~22:00, N 21:30~07:30',
        salaryDescription: '4,700만원~ (경력에 따른 추가, 월 N 6개 기준)',
        etcWelfare: '월 OFF 9개 보장',
      ),
    );
    expect(brief.hours!.monthlyNights, '6');
    expect(brief.hours!.monthlyOffs, '9');
    expect(brief.toAsk, isEmpty);
  });

  test('hours without a time of day are asked about', () {
    for (final hours in ['3교대 근무 가능자', '상근, 주 40시간 및 토요일 격주 근무']) {
      final brief = JobBrief.of(posting.copyWith(workdayWorkhrCont: hours));
      expect(brief.toAsk, contains('정확한 근무 시간'), reason: hours);
    }
  });

  test('hours that cannot be the whole job are still asked about', () {
    final brief = JobBrief.of(
      posting.copyWith(
        title: '병동 3교대 간호사 채용',
        workdayWorkhrCont: '09:00~18:00',
      ),
    );
    expect(brief.hours!.isUnclear, isTrue);
    expect(brief.toAsk, contains('정확한 근무 시간'));
  });

  test('the department is read where each source has it', () {
    expect(JobBrief.of(posting).duties!.department, '병동');
    expect(
      JobBrief.of(
        posting.copyWith(
          sourceType: JobSourceType.hospital,
          jobCont: '근무지: 소화기내과',
        ),
      ).duties!.department,
      '소화기내과',
    );
  });

  test('a bookmark\'s copy of a posting has no answers yet', () {
    expect(
      JobBrief.of(
        const JobPosting(id: 3, title: '병동 간호사 모집', companyName: '듀잇병원'),
      ).isBare,
      isTrue,
    );
  });
}
