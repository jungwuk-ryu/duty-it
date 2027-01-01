import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:get/get.dart';

import 'duty_account.dart';
import 'duty_rosters.dart';

/// The days from [first] on, or that one alone.
SelectionDays daysFrom(String first, [String? last]) =>
    SelectionDays(dutyDate(first), last == null ? null : dutyDate(last));

/// The days of a posting: when the papers have been read, when the interviews
/// are and when the last word falls.
SelectionSchedule scheduleOf({
  SelectionDays? documents,
  SelectionDays? interview,
  SelectionDays? last,
}) => SelectionSchedule({
  SelectionStep.documentResult: ?documents,
  SelectionStep.interview: ?interview,
  SelectionStep.finalResult: ?last,
});

/// The server as far as job postings go.
class JobLine extends GetxService implements ApiClient {
  /// What each posting says when it is asked for by itself.
  final postings = <int, JobPosting>{};

  /// The answer to the list, null where the server has none.
  List<JobPosting>? listed;
  bool isSilent = false;

  /// Whether the server keeps records.
  bool isOffered = true;

  /// Who is signed in.
  String? uid;
  final asked = <String>[];

  @override
  Future<RequestResult<List<JobPosting>>> getAppliedPostings() async {
    asked.add('list');
    if (isSilent) return FakeDutyApi.fail(503);
    final listed = this.listed;
    return listed == null ? FakeDutyApi.fail(404) : RequestSuccess(listed);
  }

  @override
  Future<RequestResult<JobPosting>> getJobPostingDetail(int id) async {
    asked.add('$id');
    if (isSilent) return FakeDutyApi.fail(503);
    final posting = postings[id];
    return posting == null ? FakeDutyApi.fail(404) : RequestSuccess(posting);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
