import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';

/// Bookmarks changed while a list is on its way, which its answer may not
/// know of yet.
class BookmarkChanges {
  final Map<int, bool> _changes = {};

  /// From now on the server knows of all changes so far.
  void restart() => _changes.clear();

  void add(int id, bool isBookmarked) => _changes[id] = isBookmarked;

  /// [event] with its bookmark as it was last set.
  Event event(Event event) {
    final latest = _latest(event.id, event.isBookmarked);
    return latest == null ? event : event.copyWith(isBookmarked: latest);
  }

  /// [job] with its bookmark as it was last set.
  JobPosting job(JobPosting job) {
    final latest = _latest(job.id, job.isBookmarked);
    return latest == null ? job : job.copyWith(isBookmarked: latest);
  }

  /// [program] with its bookmark as it was last set.
  VolunteerProgram volunteer(VolunteerProgram program) {
    final latest = _latest(program.id, program.isBookmarked);
    return latest == null ? program : program.copyWith(isBookmarked: latest);
  }

  /// Null when the answer has it right.
  bool? _latest(int id, bool answered) {
    final latest = _changes[id];
    return latest == answered ? null : latest;
  }
}
