import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_closing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 4));
  tearDown(() => JobPostingX.clock = DateTime.now);

  String? note(
    String words, {
    String closes = '20261231',
    String title = '병동 간호사 모집',
  }) => JobClosing.note(
    JobPosting(id: 1, title: title, receiptCloseDt: closes, jobCont: words),
  );

  test('a dated posting that closes once it hires says so', () {
    for (final words in [
      '■ 모집기간 : 채용시까지',
      '- 접수기간: 2026.12.01 ~ 채용 시까지',
      '적합자 채용 시 조기 마감될 수 있습니다.',
      '※ 충원 시 마감',
    ]) {
      expect(note(words), '채용되면 더 일찍 마감될 수 있어요', reason: words);
    }
    expect(note('', title: '진료지원전담 간호사 (경력직) 수시 채용'), isNotNull);
    expect(note('근무시간 09:00~18:00\n면접 시 개별 연락'), isNull);
  });

  test('another last day in the text is quoted', () {
    expect(
      note("7. 접수 : '26.11.23(월)~12.26(토)까지", closes: '20270103'),
      "본문에는 ‘접수 : '26.11.23(월)~12.26(토)까지’",
    );
    expect(
      note('ㆍ 모집기간 : 2026-12-14 ~ 2027-01-10', closes: '20270213'),
      '본문에는 ‘모집기간 : 2026-12-14 ~ 2027-01-10’',
    );
  });

  test('days that are not the last to apply are not', () {
    for (final words in [
      '접수기간 : 2026.12.01 ~ 12.31(목)까지',
      '- 계약직 (채용일~2027.03.31까지) : 1명',
      '접수 후 면접 : 12.28 ~ 12.29',
      '1차 접수 ~12.20까지, 2차 접수 ~12.31까지',
    ]) {
      expect(note(words), isNull, reason: words);
    }
  });

  group('a posting without a deadline', () {
    String? old(String title, DateTime? postedAt) =>
        JobClosing.note(JobPosting(id: 1, title: title, postedAt: postedAt));

    test('may be long over', () {
      final yesterday = DateTime(2026, 12, 21);
      expect(old('2013년 신규간호사 모집공고', yesterday), contains('오래된 공고'));
      expect(old('2025년 신규간호사(졸업예정자) 모집', yesterday), isNotNull);
      expect(old('신규, 경력직 간호사 상시모집', DateTime(2025, 11, 25)), isNotNull);
    });

    test('is not called old without a reason', () {
      final yesterday = DateTime(2026, 12, 21);
      expect(old('2026년 병동 간호사 모집', yesterday), isNull);
      expect(old('2026~2027년 신규간호사 모집', yesterday), isNull);
      expect(old('병동 간호사 모집', yesterday), isNull);
      // A year's hiring runs into the next.
      JobPostingX.clock = () => DateTime.utc(2027, 1, 10);
      expect(old('2026년 하반기 간호사 추가 모집', DateTime(2027, 1, 5)), isNull);
    });
  });

  test('a posting that is over has nothing to add', () {
    expect(note('접수기간 : 채용시까지', closes: '20261201'), isNull);
    expect(note('접수 ~12.26까지', closes: '20261201'), isNull);
  });
}
