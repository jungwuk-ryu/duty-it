import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/utils/bookmark_changes.dart';
import 'package:duty_it/app/core/utils/job_listing.dart';
import 'package:duty_it/app/core/utils/job_newcomers.dart';
import 'package:duty_it/app/core/utils/listing_label.dart';
import 'package:duty_it/app/modules/bookmark/bookmark_verification.dart';
import 'package:duty_it/app/services/job_filter/job_filter_matcher.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';

/// Hospitals that recruit new nurses now, whichever page of the job list
/// they would be on. The server cannot tell them apart, so its search finds
/// the likely ones and [JobNewcomers] reads them.
class NewNurseJobsController extends GetxController {
  NewNurseJobsController({FirebaseAuth? auth}) : _firebaseAuth = auth;

  static const _searches = ['신규', '신입'];
  static const _pageSize = 100;

  /// More than a search has ever found, so a server that never ends its
  /// pages does not keep the app asking.
  static const _maxPages = 3;

  final FirebaseAuth? _firebaseAuth;
  FirebaseAuth get _auth => _firebaseAuth ?? FirebaseAuth.instance;
  StreamSubscription<User?>? _authSubscription;

  final Rxn<List<Rx<JobPosting>>> _jobs = Rxn();
  final RxBool _isLoading = false.obs;
  final RxBool _hasFailed = false.obs;
  int _revision = 0;

  final _bookmarkChanges = BookmarkChanges();

  /// The first to close on top and those without a day last. Null until they
  /// have loaded.
  List<Rx<JobPosting>>? get jobs => _jobs.value;

  bool get isLoading => _isLoading.value;

  /// The last try could not reach the server.
  bool get hasFailed => _hasFailed.value;

  /// Those under the rest of the list's [filter]. Whom it is for is plain
  /// already, and new nurses' wards seldom tell their shifts.
  List<Rx<JobPosting>> matching(JobFilter filter) {
    final own = filter.copyWith(careerFilters: const {}, shifts: const {});
    return [
      for (final job in jobs ?? const <Rx<JobPosting>>[])
        if (!job.value.isClosed && JobFilterMatcher.matches(job.value, own))
          job,
    ];
  }

  @override
  void onInit() {
    super.onInit();
    // Postings carry the account's bookmarks, so another's are of no use even
    // until the new ones have loaded.
    var lastUid = _auth.currentUser?.uid;
    _authSubscription = _auth.authStateChanges().listen((user) {
      if (isClosed || lastUid == user?.uid) return;
      lastUid = user?.uid;
      if (_revision == 0) return;
      _jobs.value = null;
      load();
    });
  }

  @override
  void onClose() {
    _authSubscription?.cancel();
    super.onClose();
  }

  /// Loads them the first time they are looked at. If that fails, it is up
  /// to the person to try again.
  void loadOnce() {
    if (_revision == 0) load();
  }

  /// Keeps what it has if the server cannot be reached.
  Future<void> load() async {
    final revision = ++_revision;
    _bookmarkChanges.restart();
    _isLoading.value = true;
    try {
      final unverified = <int>{};
      final found = await Future.wait(
        _searches.map((keyword) => _search(keyword, unverified)),
      );
      if (isClosed || revision != _revision) return;
      _hasFailed.value = found.contains(null);
      if (_hasFailed.value) return;
      final byId = <int, JobPosting>{};
      for (final (index, job) in found.expand((jobs) => jobs!).indexed) {
        if (index > 0 && index % JobListing.perFrame == 0) {
          await Future<void>.delayed(Duration.zero);
          if (isClosed || revision != _revision) return;
        }
        if (isRecruiting(job)) byId[job.id] = job;
      }
      _jobs.value = [
        for (final job in byId.values.toList()..sort(_byDeadline))
          _bookmarkChanges.job(job).obs
            ..needsBookmarkRefresh = unverified.contains(job.id),
      ];
    } finally {
      if (!isClosed && revision == _revision) _isLoading.value = false;
    }
  }

  /// Null if the server cannot be reached.
  Future<List<JobPosting>?> _search(String keyword, Set<int> unverified) async {
    final jobs = <JobPosting>[];
    String? cursor;
    for (var page = 0; page < _maxPages; page++) {
      final result = await Get.find<ApiClient>().getJobPostings(
        cursor: cursor,
        bookmarked: false,
        size: _pageSize,
        field: JobSortingType.closingSoon.field,
        workRegions: const [],
        employmentTypes: const [],
        searchKeyword: keyword,
      );
      if (result is! RequestSuccess<JobPostingsResponse>) return null;
      jobs.addAll(result.data.jobs);
      if (result.guestFallback) {
        unverified.addAll(result.data.jobs.map((job) => job.id));
      }
      cursor = result.data.pageInfo.nextCursor;
      if (!result.data.pageInfo.hasNext || cursor == null) break;
    }
    return jobs;
  }

  /// Whether [job] is out for the new nurses of now: it names the class that
  /// graduates next, or no class but a day still to come. One with neither
  /// may have been up for years.
  static bool isRecruiting(JobPosting job) {
    final newcomers = JobNewcomers.of(job);
    if (job.isClosed || !newcomers.mayTakeNewcomers || newcomers.isPast) {
      return false;
    }
    if (!newcomers.isRecruitment && newcomers.takesGraduates != true) {
      return false;
    }
    return switch (newcomers.classOf) {
      final year? => year == JobNewcomers.currentClass,
      null => job.deadline != null,
    };
  }

  /// The first to close on top and, of those that close together, the newest.
  static int _byDeadline(JobPosting a, JobPosting b) {
    final byDay = _daysToGo(a).compareTo(_daysToGo(b));
    return byDay != 0 ? byDay : b.id.compareTo(a.id);
  }

  /// Those without a day come after the rest, each kind of them together.
  static int _daysToGo(JobPosting job) {
    const undated = 1 << 20;
    if (JobListing.of(job).deadline.$2 == ListingTone.unsure) return undated;
    return job.daysLeft ??
        switch (job.closing) {
          JobCloseType.onHire => undated + 1,
          JobCloseType.ongoing => undated + 2,
          JobCloseType.fixed || JobCloseType.unknown => undated + 3,
        };
  }

  void applyJobBookmark(int jobId, bool isBookmarked) {
    _bookmarkChanges.add(jobId, isBookmarked);
    for (final job in jobs ?? const <Rx<JobPosting>>[]) {
      if (job.value.id != jobId) continue;
      job.value = job.value.copyWith(isBookmarked: isBookmarked);
    }
  }
}
