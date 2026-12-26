import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/listing_groups.dart';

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
    return ListingGroups.cameIn(
      DateTime.utc(day.year, day.month, day.day),
      today: DateTime.utc(now.year, now.month, now.day),
      what: '들어온 공고',
    );
  }

  static String _closes(int? daysLeft) =>
      daysLeft == null ? '마감일이 없는 공고' : ListingGroups.closes(daysLeft);
}
