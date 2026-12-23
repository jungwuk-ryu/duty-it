import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_list_groups.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // One in the afternoon in Korea, on a Tuesday.
  setUp(() => JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 4));
  tearDown(() => JobPostingX.clock = DateTime.now);

  test('the latest postings fall into the days they came in', () {
    String? group(DateTime? postedAt) => JobListGroups.of(
      JobPosting(id: 1, postedAt: postedAt),
      JobSortingType.latest,
    );
    expect(group(DateTime(2026, 12, 22, 9)), '오늘 들어온 공고');
    expect(group(DateTime(2026, 12, 21, 23, 59)), '어제 들어온 공고');
    expect(group(DateTime(2026, 12, 20)), '12월 20일 일요일');
    expect(group(DateTime(2025, 12, 30)), '2025년 12월 30일 화요일');
    expect(group(null), '등록일을 알 수 없는 공고');
    expect(
      group(DateTime.utc(2026, 12, 20, 15, 30)),
      '어제 들어온 공고',
      reason: 'past midnight in Korea by then',
    );
    expect(
      group(DateTime(2026, 12, 23)),
      '오늘 들어온 공고',
      reason: 'the phone may be behind the server',
    );
  });

  test('postings by deadline fall into how soon they close', () {
    String? group(String day) => JobListGroups.of(
      JobPosting(id: 1, receiptCloseDt: day),
      JobSortingType.closingSoon,
    );
    expect(group('20261222'), '오늘 마감');
    expect(group('20261223'), '내일 마감');
    expect(group('20261224'), '일주일 안에 마감');
    expect(group('20261229'), '일주일 안에 마감');
    expect(group('20261230'), '그 뒤에 마감');
    expect(group('채용시까지'), '마감일이 없는 공고');
    expect(group('20261221'), '마감된 공고');
  });

  test('pay and distance have no such stretches', () {
    final job = JobPosting(id: 1, postedAt: DateTime(2026, 12, 22));
    expect(JobListGroups.of(job, JobSortingType.salary), isNull);
    expect(JobListGroups.of(job, JobSortingType.nearest), isNull);
  });
}
