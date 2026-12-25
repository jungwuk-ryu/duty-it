import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';

/// The stretches a sorted list of postings falls into: the days they came
/// in, or how soon they close.
abstract final class JobListGroups {
  /// The stretch [job] is in, or null for an order that has none.
  static String? of(JobPosting job, JobSortingType sort) => switch (sort) {
    JobSortingType.latest => _cameIn(job.postedAt),
    // A list left open past midnight still holds yesterday's last ones.
    JobSortingType.closingSoon when job.isClosed => '마감된 공고',
    JobSortingType.closingSoon => _closes(job.daysLeft),
    JobSortingType.salary || JobSortingType.nearest => null,
  };

  static String _cameIn(DateTime? postedAt) {
    if (postedAt == null) return '등록일을 알 수 없는 공고';
    final day = postedAt.seoulWallTime;
    final now = JobPostingX.now;
    final days = DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return switch (days) {
      >= 0 => '오늘 들어온 공고',
      -1 => '어제 들어온 공고',
      _ => [
        if (day.year != now.year) '${day.year}년',
        '${day.month}월 ${day.day}일',
        '${AppUtils.weekDay2Text(day.weekday)}요일',
      ].join(' '),
    };
  }

  static String _closes(int? daysLeft) => switch (daysLeft) {
    null => '마감일이 없는 공고',
    0 => '오늘 마감',
    1 => '내일 마감',
    <= 7 => '일주일 안에 마감',
    _ => '그 뒤에 마감',
  };
}
