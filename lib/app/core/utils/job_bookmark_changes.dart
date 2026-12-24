import 'package:duty_it/app/core/models/job_posting.dart';

/// Bookmarks changed while a list of postings is on its way, which its answer
/// may not know of yet.
class JobBookmarkChanges {
  final Map<int, bool> _changes = {};

  /// From now on the server knows of all changes so far.
  void restart() => _changes.clear();

  void add(int jobId, bool isBookmarked) => _changes[jobId] = isBookmarked;

  /// [job] with its bookmark as it was last set.
  JobPosting apply(JobPosting job) {
    final latest = _changes[job.id];
    return latest == null || latest == job.isBookmarked
        ? job
        : job.copyWith(isBookmarked: latest);
  }
}
