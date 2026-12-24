import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/bookmark_changes.dart';
import 'package:duty_it/app/core/utils/company_text.dart';
import 'package:duty_it/app/core/utils/map_search.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:url_launcher/url_launcher.dart';

/// A company's page: what it is, its bookmark and alert, and the postings it
/// has open. It opens at once with what the list knew of the company and
/// fills in the rest as it loads.
class CompanyDetailController extends GetxController {
  CompanyDetailController(
    Company company, {
    ApiClient Function()? api,
    CompanyService Function()? service,
  }) : company = company.obs,
       _api = api ?? Get.find<ApiClient>,
       _service = service ?? CompanyService.ensureRegistered;

  final ApiClient Function() _api;
  final CompanyService Function() _service;

  static const jobPageSize = 10;

  final Rx<Company> company;
  int get id => company.value.id;

  final RxBool isLoading = false.obs;

  /// The company could not be loaded at all, and nothing is shown of it.
  final RxBool hasLoadError = false.obs;

  final Rx<PagingState<String?, Rx<JobPosting>>> _jobs =
      PagingState<String?, Rx<JobPosting>>().obs;
  PagingState<String?, Rx<JobPosting>> get jobs => _jobs.value;

  int _jobsGeneration = 0;
  final _jobBookmarkChanges = BookmarkChanges();

  CompanyService get service => _service();

  StreamSubscription<CompanyBookmarkChange>? _bookmarkChanges;

  /// The company pages open now. Each keeps its own copies of postings.
  static final _open = <CompanyDetailController>{};

  /// A posting bookmarked on another screen, shown on every company page
  /// that lists it.
  static void applyJobBookmarkEverywhere(int jobId, bool isBookmarked) {
    for (final page in _open) {
      page.applyJobBookmark(jobId, isBookmarked);
    }
  }

  @override
  void onInit() {
    super.onInit();
    _open.add(this);
    // Also undone from the message a removal leaves, or changed on another
    // page.
    _bookmarkChanges = service.changes.listen((change) {
      if (change.company.id == id) _showBookmark(change.isBookmarked);
    });
    unawaited(
      FirebaseAnalytics.instance
          .logSelectContent(contentType: 'company', itemId: '$id')
          .catchError((_) {}),
    );
  }

  @override
  void onReady() {
    super.onReady();
    unawaited(load());
  }

  @override
  void onClose() {
    _open.remove(this);
    unawaited(_bookmarkChanges?.cancel());
    super.onClose();
  }

  /// Loads the company, its alert and its first postings, all afresh. The
  /// alert may have changed on another screen or device since the last look.
  Future<void> load() async {
    unawaited(service.loadAlerts(force: true));
    await Future.wait([_loadCompany(), refreshJobs()]);
  }

  Future<void> _loadCompany() async {
    isLoading.value = true;
    hasLoadError.value = false;
    final mark = service.mark;
    try {
      final result = await _api().getCompanyDetail(id);
      if (isClosed) return;
      if (result is RequestSuccess<Company>) {
        company.value = _keepNewer(_keepKnown(result.data), mark);
        service.remember([company.value], since: mark);
      } else {
        // The list already showed the company: keep it on screen.
        hasLoadError.value = company.value.name.isEmpty;
      }
    } catch (_) {
      if (!isClosed) hasLoadError.value = company.value.name.isEmpty;
    } finally {
      if (!isClosed) isLoading.value = false;
    }
  }

  /// A server that does not count postings yet leaves the list's count.
  Company _keepKnown(Company loaded) => loaded.copyWith(
    activeJobPostingCount:
        loaded.activeJobPostingCount ?? company.value.activeJobPostingCount,
  );

  /// A bookmark changed while the company loaded is newer than the answer,
  /// whose count is then off by that change.
  Company _keepNewer(Company loaded, int mark) {
    if (!service.bookmarkChangedSince(id, mark)) return loaded;
    final now = service.isBookmarked(company.value);
    final count = loaded.bookmarkCount;
    return loaded.copyWith(
      isBookmarked: now,
      bookmarkCount: count == null || now == loaded.isBookmarked
          ? count
          : math.max(0, count + (now ? 1 : -1)),
    );
  }

  Future<void> refreshJobs() async {
    final generation = ++_jobsGeneration;
    _jobs.value = PagingState<String?, Rx<JobPosting>>();
    await _fetchJobs(generation);
  }

  Future<void> fetchNextJobs() async {
    final state = jobs;
    if (state.isLoading || !state.hasNextPage || state.error != null) return;
    await _fetchJobs(_jobsGeneration);
  }

  Future<void> retryJobs() async {
    if (jobs.error == null) return;
    _jobs.value = jobs.copyWith(error: null);
    await _fetchJobs(_jobsGeneration);
  }

  Future<void> _fetchJobs(int generation) async {
    final cursor = jobs.keys?.lastOrNull;
    _jobBookmarkChanges.restart();
    _jobs.value = jobs.copyWith(isLoading: true, error: null);
    RequestResult<JobPostingsResponse> result;
    try {
      result = await _api().getJobPostings(
        cursor: cursor,
        bookmarked: false,
        size: jobPageSize,
        workRegions: const [],
        employmentTypes: const [],
        companyId: id,
      );
    } catch (_) {
      result = RequestFail(null);
    }
    if (isClosed || generation != _jobsGeneration) return;
    if (result is! RequestSuccess<JobPostingsResponse>) {
      _jobs.value = jobs.copyWith(isLoading: false, error: result);
      return;
    }
    final response = result.data;
    // Every posting the company filter returns names this company.
    final own = [
      for (final job in response.jobs)
        if (job.companyId == id) job,
    ];
    // A server without the company filter sends every posting, some with no
    // company at all: keep this company's and stop rather than page through
    // all of them.
    final filtered = own.length != response.jobs.length;
    final shown = {for (final job in jobs.items ?? const []) job.value.id};
    _jobs.value = jobs.copyWith(
      isLoading: false,
      pages: [
        ...?jobs.pages,
        [
          for (final job in own)
            if (shown.add(job.id)) _jobBookmarkChanges.job(job).obs,
        ],
      ],
      keys: [...?jobs.keys, response.pageInfo.nextCursor],
      hasNextPage:
          !filtered &&
          response.pageInfo.hasNext &&
          response.pageInfo.nextCursor != cursor,
    );
  }

  /// A posting bookmarked elsewhere, so this list shows it too.
  void applyJobBookmark(int jobId, bool isBookmarked) {
    _jobBookmarkChanges.add(jobId, isBookmarked);
    for (final jobRx in jobs.items ?? const <Rx<JobPosting>>[]) {
      if (jobRx.value.id == jobId) {
        jobRx.value = jobRx.value.copyWith(isBookmarked: isBookmarked);
      }
    }
  }

  Future<void> toggleBookmark() async {
    final now = await service.toggleBookmark(company.value, offerAlert: false);
    if (now != null && !isClosed) _showBookmark(now);
  }

  /// The count came with whether the user is in it, so it changes only when
  /// that does.
  void _showBookmark(bool now) {
    final shown = company.value;
    if (now == shown.isBookmarked) return;
    final count = shown.bookmarkCount;
    company.value = shown.copyWith(
      isBookmarked: now,
      bookmarkCount: count == null ? null : math.max(0, count + (now ? 1 : -1)),
    );
  }

  Future<void> toggleAlert() => service.toggleAlert(company.value);

  Future<void> openHomepage() async {
    final uri = CompanyText.homepage(company.value);
    if (uri == null) return;
    if (await _launch(uri, LaunchMode.inAppBrowserView)) return;
    AppUtils.showSnackBar('홈페이지를 열지 못했어요.');
  }

  Future<void> openMap() async {
    final address = CompanyText.address(company.value);
    if (address.isEmpty) return;
    await MapSearch.open(address);
  }

  static Future<bool> _launch(Uri uri, LaunchMode mode) async {
    try {
      return await launchUrl(uri, mode: mode);
    } catch (_) {
      return false;
    }
  }
}
