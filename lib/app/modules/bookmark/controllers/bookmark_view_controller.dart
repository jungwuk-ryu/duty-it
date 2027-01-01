import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/company/views/company_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/settings/models/subscription_keyword.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_matcher.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/search_filter/event_list_scope.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/volunteer_bookmarks.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:synchronized/synchronized.dart';

enum BookmarkContentTab { event, volunteer, job, company }

class BookmarkViewController extends GetxController {
  static const int _eventPageSize = 5;
  static const int _jobPageSize = 10;
  static const int _localFilterJobPageSize = 100;
  static const int _bookmarkPageIndex = 2;
  static const int _volunteerPageSize = 50;
  // Bound the work for a single refresh even if the server never terminates.
  static const int _maxVolunteerPages = 20;

  final ScrollController scrollController = ScrollController();
  final TextEditingController searchTextEditingController =
      TextEditingController();
  final RxString searchQuery = ''.obs;
  FirebaseAnalytics get analytics => FirebaseAnalytics.instance;

  AppSettingsService get _settingsService => Get.find<AppSettingsService>();
  SearchFilterService get _eventFilterService =>
      Get.find<SearchFilterService>();
  JobFilterService get _jobFilterService => Get.find<JobFilterService>();
  JobFilter get jobFilter => _jobFilterService.filter.forBookmarks;

  final Rx<BookmarkContentTab> _selectedTab = BookmarkContentTab.job.obs;
  BookmarkContentTab get selectedTab => _selectedTab.value;
  set selectedTab(BookmarkContentTab tab) {
    if (_selectedTab.value == tab) return;
    _selectedTab.value = tab;
  }

  final Rx<EventSortingType> _eventSortingType = EventSortingType.latest.obs;
  EventSortingType get eventSortingType => _eventSortingType.value;
  set eventSortingType(EventSortingType type) {
    _eventSortingType.value = type;
    _settingsService.eventSortingType.value = type.name;
  }

  final Rx<JobSortingType> _jobSortingType = JobSortingType.latest.obs;
  JobSortingType get jobSortingType => _jobSortingType.value;
  set jobSortingType(JobSortingType type) {
    _jobSortingType.value = type;
    _settingsService.jobSortingType.value = type.name;
  }

  final Rx<PagingState<String?, Rx<Event>>> _eventPagingState =
      PagingState<String?, Rx<Event>>(isLoading: true).obs;
  PagingState<String?, Rx<Event>> get eventPagingState =>
      _eventPagingState.value;
  set eventPagingState(PagingState<String?, Rx<Event>> state) =>
      _eventPagingState.value = state;

  final Rx<PagingState<String?, Rx<JobPosting>>> _jobPagingState =
      PagingState<String?, Rx<JobPosting>>(isLoading: true).obs;
  PagingState<String?, Rx<JobPosting>> get jobPagingState =>
      _jobPagingState.value;
  set jobPagingState(PagingState<String?, Rx<JobPosting>> state) =>
      _jobPagingState.value = state;

  final Lock _eventPageFetchLock = Lock();
  final Lock _jobPageFetchLock = Lock();
  final RxBool _hasNewNotification = false.obs;
  bool get hasNewNotification => _hasNewNotification.value;
  bool _eventOnlyFinishedMode = false;
  Set<String> _eventCursors = {};

  // Bookmarks let go while a page loads, whose answer may be older than that.
  final _eventsLetGoWhileLoading = <int>{};
  final _jobsLetGoWhileLoading = <int>{};

  bool get isEventTab => selectedTab == BookmarkContentTab.event;
  bool get isVolunteerTab => selectedTab == BookmarkContentTab.volunteer;
  bool get isJobTab => selectedTab == BookmarkContentTab.job;
  bool get isCompanyTab => selectedTab == BookmarkContentTab.company;

  // Companies and volunteer programs load at once and are searched here.
  bool get _searchesLoadedList => isCompanyTab || isVolunteerTab;

  /// Bookmarked volunteer programs, the latest first. The server keeps them
  /// apart from event bookmarks and searches none of them, so they load at
  /// once and the search filters them here.
  final RxList<Rx<VolunteerProgram>> volunteerPrograms =
      <Rx<VolunteerProgram>>[].obs;
  final RxBool isLoadingVolunteers = false.obs;
  final RxBool hasVolunteerError = false.obs;
  int _volunteerGeneration = 0;
  final _volunteersLetGoWhileLoading = <int>{};

  List<Rx<VolunteerProgram>> get visibleVolunteerPrograms {
    final query = SubscriptionKeyword.normalize(searchQuery.value);
    if (query.isEmpty) return volunteerPrograms;
    return [
      for (final programRx in volunteerPrograms)
        if (SubscriptionKeyword.normalize(programRx.value.title)
                .contains(query) ||
            SubscriptionKeyword.normalize(programRx.value.organization.name)
                .contains(query))
          programRx,
    ];
  }

  /// Bookmarked companies, the latest first. There are few, so they load at
  /// once and the search filters them here.
  final RxList<Company> companies = <Company>[].obs;
  final RxBool isLoadingCompanies = false.obs;
  final RxBool hasCompanyError = false.obs;
  bool _companiesLoaded = false;
  int _companyGeneration = 0;
  final _changesWhileLoading = <CompanyBookmarkChange>[];
  StreamSubscription<CompanyBookmarkChange>? _companyChanges;

  List<Company> get visibleCompanies {
    final query = SubscriptionKeyword.normalize(searchQuery.value);
    if (query.isEmpty) return companies;
    return [
      for (final company in companies)
        if (SubscriptionKeyword.normalize(company.name).contains(query))
          company,
    ];
  }

  @override
  void onInit() {
    super.onInit();

    _eventSortingType.value = EventSortingType.fromName(
      _settingsService.eventSortingType.value,
    );
    final jobSort = JobSortingType.fromName(
      _settingsService.jobSortingType.value,
    );
    // Saved postings are listed without the phone's place.
    _jobSortingType.value = jobSort.needsLocation
        ? JobSortingType.latest
        : jobSort;

    searchTextEditingController.addListener(() {
      final query = searchTextEditingController.text.trim();
      if (query != searchQuery.value) searchQuery.value = query;
    });

    debounce(searchQuery, (_) async {
      analytics.logSearch(searchTerm: searchQuery.value);
      // Companies and volunteer programs are filtered as the user types.
      if (!_searchesLoadedList) await refreshCurrent();
    }, time: const Duration(milliseconds: 500));

    _companyChanges = CompanyService.ensureRegistered().changes.listen(
      applyCompanyBookmark,
    );

    ever(_selectedTab, (_) async {
      HapticFeedback.lightImpact();
      await refreshCurrent();
    });

    ever(_eventFilterService.filterRx, (_) {
      if (isEventTab) refreshCurrent();
    });
    var shownWith = jobFilter;
    ever(_jobFilterService.filterRx, (_) {
      if (shownWith == jobFilter) return;
      shownWith = jobFilter;
      if (isJobTab) refreshCurrent();
    });
    ever(_eventSortingType, (_) {
      if (isEventTab) refreshCurrent();
    });
    ever(_jobSortingType, (_) {
      if (isJobTab) refreshCurrent();
    });

    checkNewNotification();
  }

  @override
  void onClose() {
    unawaited(_companyChanges?.cancel());
    searchTextEditingController.dispose();
    scrollController.dispose();
    super.onClose();
  }

  Future<void> refreshCurrent() async {
    if (!Get.find<AuthService>().isLoggined()) return;

    if (isEventTab) {
      await fetchNextEventPage(clearPage: true);
      return;
    }
    if (isVolunteerTab) {
      await fetchVolunteerBookmarks();
      return;
    }
    if (isCompanyTab) {
      await fetchCompanies();
      return;
    }
    await fetchNextJobPage(clearPage: true);
  }

  Future<void> fetchVolunteerBookmarks() async {
    if (!Get.find<AuthService>().isLoggined()) return;
    final generation = ++_volunteerGeneration;
    if (!isLoadingVolunteers.value) _volunteersLetGoWhileLoading.clear();
    isLoadingVolunteers.value = true;
    hasVolunteerError.value = false;
    try {
      final api = Get.find<ApiClient>();
      final loaded = <int, VolunteerProgram>{};
      final cursors = <String>{};
      String? cursor;
      for (var page = 0; page < _maxVolunteerPages; page++) {
        final result = await api.getVolunteerBookmarks(
          cursor: cursor,
          size: _volunteerPageSize,
        );
        if (isClosed || generation != _volunteerGeneration) return;
        if (result is! RequestSuccess<VolunteerProgramPage>) {
          hasVolunteerError.value = true;
          return;
        }
        for (final program in result.data.programs) {
          loaded.putIfAbsent(program.id, () => program);
        }
        final info = result.data.pageInfo;
        if (!info.hasNext) break;
        final next = info.nextCursor;
        if (next == null ||
            next.trim().isEmpty ||
            !cursors.add(next) ||
            page + 1 == _maxVolunteerPages) {
          // Show a partial list on first load, but never replace a previous
          // list or report an empty search as conclusive.
          hasVolunteerError.value = true;
          if (volunteerPrograms.isNotEmpty) return;
          break;
        }
        cursor = next;
      }
      volunteerPrograms.assignAll([
        for (final program in loaded.values)
          // Programs let go while the list loaded are newer than the answer.
          if (!_volunteersLetGoWhileLoading.contains(program.id))
            program.copyWith(isBookmarked: true).obs,
      ]);
      _volunteersLetGoWhileLoading.clear();
    } catch (e, st) {
      if (!isClosed && generation == _volunteerGeneration) {
        hasVolunteerError.value = true;
      }
      unawaited(
        reportError('Volunteer bookmarks failed (${e.runtimeType})', st),
      );
    } finally {
      if (!isClosed && generation == _volunteerGeneration) {
        isLoadingVolunteers.value = false;
      }
    }
  }

  Future<void> fetchCompanies() async {
    if (!Get.find<AuthService>().isLoggined()) return;
    final generation = ++_companyGeneration;
    if (!isLoadingCompanies.value) _changesWhileLoading.clear();
    isLoadingCompanies.value = true;
    hasCompanyError.value = false;
    final service = CompanyService.ensureRegistered();
    final mark = service.mark;
    try {
      final result = await Get.find<ApiClient>().getBookmarkedCompanies();
      if (isClosed || generation != _companyGeneration) return;
      if (result is RequestSuccess<List<Company>>) {
        // Bookmarked, whatever an older server says of each.
        final loaded = [
          for (final company in result.data)
            company.copyWith(isBookmarked: true),
        ];
        service.remember(loaded, since: mark);
        // So each company shows whether its alert is on.
        unawaited(service.loadAlerts());
        companies.assignAll(loaded);
        _companiesLoaded = true;
        // Bookmarks changed while the list loaded are newer than the answer.
        final changes = List.of(_changesWhileLoading);
        _changesWhileLoading.clear();
        changes.forEach(_applyCompanyBookmark);
      } else {
        hasCompanyError.value = true;
      }
    } catch (e, st) {
      if (!isClosed && generation == _companyGeneration) {
        hasCompanyError.value = true;
      }
      unawaited(reportError('Company bookmarks failed (${e.runtimeType})', st));
    } finally {
      if (!isClosed && generation == _companyGeneration) {
        isLoadingCompanies.value = false;
      }
    }
  }

  /// A company bookmarked or let go anywhere in the app.
  @visibleForTesting
  void applyCompanyBookmark(CompanyBookmarkChange change) {
    // The list on its way is older than this change: it is applied again.
    if (isLoadingCompanies.value) _changesWhileLoading.add(change);
    _applyCompanyBookmark(change);
  }

  void _applyCompanyBookmark(CompanyBookmarkChange change) {
    final id = change.company.id;
    if (!change.isBookmarked) {
      companies.removeWhere((company) => company.id == id);
      return;
    }
    if (!_companiesLoaded) return;
    if (companies.any((company) => company.id == id)) return;
    companies.insert(0, change.company.copyWith(isBookmarked: true));
  }

  void openCompanySearch() => Get.toNamed(Routes.COMPANIES);

  void openCompany(Company company) => CompanyDetailView.open(company);

  Future<void> onPullToRefresh() async {
    await refreshCurrent();
    await checkNewNotification();
  }

  void scrollUpBookmarkList() {
    if (!scrollController.hasClients) return;

    scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.ease,
    );
  }

  void resetCurrentFilter() {
    if (_searchesLoadedList) return;
    if (isEventTab) {
      _eventFilterService.resetFilter(false);
      return;
    }
    // The shifts show in the job list alone, and are let go of there.
    _jobFilterService.updateFilter(
      JobFilter(shifts: _jobFilterService.filter.shifts),
    );
  }

  void openCurrentFilterPage() {
    if (_searchesLoadedList) return;
    if (isEventTab) {
      Get.toNamed(Routes.SEARCH_FILTER, arguments: _eventListScope);
      return;
    }
    Get.toNamed(
      Routes.JOB_FILTER,
      arguments: JobFilterScope(
        isBookmarks: true,
        searchKeyword: searchQuery.isEmpty ? null : searchQuery.value,
      ),
    );
  }

  Future<void> checkNewNotification() async {
    if (!Get.find<AuthService>().isLoggined()) {
      _hasNewNotification.value = false;
      return;
    }

    final api = Get.find<ApiClient>();
    final result = await api.getNotificationList(0, size: 1);
    if (result is RequestFail) return;

    final notiList = (result as RequestSuccess<List<AppNotification>>).data;
    _hasNewNotification.value = notiList.isNotEmpty && !notiList.first.isRead;
  }

  Future<void> openNotificationsPage() async {
    if (!Get.find<AuthService>().isLoggined()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }

    await Get.toNamed(Routes.NOTIFICATIONS);
    checkNewNotification();
  }

  Future<void> fetchNextEventPage({bool clearPage = false}) async {
    if (isClosed || !Get.find<AuthService>().isLoggined()) return;
    if (!clearPage &&
        (eventPagingState.isLoading || !eventPagingState.hasNextPage)) {
      return;
    }

    await _eventPageFetchLock.synchronized(
      () async => _fetchNextEventPage(clearPage: clearPage),
    );
  }

  /// The bookmarked events as they are listed now, but for their filter.
  EventListScope get _eventListScope => EventListScope(
    sort: eventSortingType,
    searchKeyword: searchQuery.isEmpty ? null : searchQuery.value,
    isBookmarks: true,
  );

  Future<void> _fetchNextEventPage({bool clearPage = false}) async {
    if (clearPage) {
      _eventOnlyFinishedMode = false;
      _eventCursors.clear();
    }
    _eventsLetGoWhileLoading.clear();

    eventPagingState = eventPagingState.copyWith(
      isLoading: true,
      hasNextPage: true,
      error: null,
      keys: clearPage ? null : const Omit(),
      pages: clearPage ? null : const Omit(),
    );

    final filter = _eventFilterService.filter;
    final currentKeys = clearPage
        ? <String?>[]
        : List<String?>.from(eventPagingState.keys ?? const <String?>[]);
    var pageKey = currentKeys.isEmpty ? null : currentKeys.last;
    var onlyFinished = _eventOnlyFinishedMode;

    if (!onlyFinished &&
        pageKey == null &&
        filter.includeFinished &&
        currentKeys.isNotEmpty) {
      onlyFinished = true;
    }

    final cursors = pageKey == null ? <String>{} : {..._eventCursors};

    var hasError = false;
    try {
      while (true) {
        final reqResult = await _eventListScope.load(
          filter,
          hasEnded: onlyFinished,
          cursor: pageKey,
          size: _eventPageSize,
        );

        if (isClosed) return;
        if (reqResult is! RequestSuccess<EventsResponse>) {
          throw _BookmarkRequestFailure(reqResult as RequestFail);
        }

        final pageInfo = reqResult.data.pageInfo;
        final next = _nextCursor(
          pageInfo.hasNext,
          pageInfo.nextCursor,
          cursors,
          empty: reqResult.data.events.isEmpty,
        );
        final events = [
          for (final event in reqResult.data.events)
            if (!_eventsLetGoWhileLoading.contains(event.id)) event.obs,
        ];

        // All rows on this page may have been removed while it was in flight.
        // An empty list cannot trigger the paged view's next request.
        if (events.isEmpty && next != null) {
          pageKey = next;
          continue;
        }

        if (!onlyFinished && filter.includeFinished && events.isEmpty) {
          onlyFinished = true;
          cursors.clear();
          pageKey = null;
          continue;
        }
        final hasNext = filter.includeFinished
            ? (onlyFinished ? pageInfo.hasNext : true)
            : pageInfo.hasNext;

        // Commit the phase and cursor together. If the finished request fails,
        // a retry must not reuse an active-page cursor for the finished group.
        _eventOnlyFinishedMode = onlyFinished;
        _eventCursors = cursors;
        eventPagingState = eventPagingState.copyWith(
          keys: [...currentKeys, next],
          // The pages as they are now, without what left them meanwhile.
          pages: [...?eventPagingState.pages, events],
          hasNextPage: hasNext,
        );
        break;
      }
    } catch (e, st) {
      hasError = true;
      if (kDebugMode && e is _BookmarkRequestFailure) {
        AppUtils.showSnackBar(
          '북마크한 행사 목록을 불러오지 못했습니다: ${e.fail.serverFail?.message ?? ''}',
        );
      }
      unawaited(reportError('Event bookmarks failed (${e.runtimeType})', st));
    } finally {
      if (hasError) {
        eventPagingState = eventPagingState.copyWith(
          keys: clearPage ? [] : const Omit(),
          pages: clearPage ? [] : const Omit(),
          error: true,
        );
      }
      eventPagingState = eventPagingState.copyWith(isLoading: false);
    }
  }

  Future<void> fetchNextJobPage({bool clearPage = false}) async {
    if (isClosed || !Get.find<AuthService>().isLoggined()) return;
    if (!clearPage &&
        (jobPagingState.isLoading || !jobPagingState.hasNextPage)) {
      return;
    }

    await _jobPageFetchLock.synchronized(
      () async => _fetchNextJobPage(clearPage: clearPage),
    );
  }

  Future<void> _fetchNextJobPage({bool clearPage = false}) async {
    _jobsLetGoWhileLoading.clear();
    jobPagingState = jobPagingState.copyWith(
      isLoading: true,
      hasNextPage: true,
      error: null,
      keys: clearPage ? null : const Omit(),
      pages: clearPage ? null : const Omit(),
    );

    final filter = jobFilter;
    final currentKeys = clearPage
        ? <String?>[]
        : List<String?>.from(jobPagingState.keys ?? const <String?>[]);
    final pageKey = currentKeys.isEmpty ? null : currentKeys.last;

    var hasError = false;
    try {
      final cursors = currentKeys.whereType<String>().toSet();
      var nextCursor = pageKey;
      final jobs = <JobPosting>[];
      final localFilter = JobFilterMatcher.localOnlyFilter(filter);
      final requiresLocalFiltering = _requiresLocalFiltering(localFilter);
      final requestSize = requiresLocalFiltering
          ? _localFilterJobPageSize
          : _jobPageSize;

      do {
        final reqResult = await Get.find<ApiClient>().getJobPostings(
          bookmarked: true,
          cursor: nextCursor,
          size: requestSize,
          field: jobSortingType.field,
          searchKeyword: searchQuery.isEmpty ? null : searchQuery.value,
          workRegions: filter.workRegions.toList(growable: false),
          employmentTypes: filter.employmentTypes.toList(growable: false),
        );

        if (isClosed) return;
        if (reqResult is! RequestSuccess<JobPostingsResponse>) {
          throw _BookmarkRequestFailure(reqResult as RequestFail);
        }

        final response = reqResult.data;
        final pageInfo = response.pageInfo;
        jobs.addAll(
          response.jobs.where(
            (job) =>
                !_jobsLetGoWhileLoading.contains(job.id) &&
                JobFilterMatcher.matches(job, localFilter),
          ),
        );
        nextCursor = _nextCursor(
          pageInfo.hasNext,
          pageInfo.nextCursor,
          cursors,
          empty: response.jobs.isEmpty,
        );
      } while (jobs.isEmpty && nextCursor != null);

      jobPagingState = jobPagingState.copyWith(
        keys: [...currentKeys, nextCursor],
        // The pages as they are now, without what left them meanwhile.
        pages: [
          ...?jobPagingState.pages,
          [for (final job in jobs) job.obs],
        ],
        hasNextPage: nextCursor != null,
      );
    } catch (e, st) {
      hasError = true;
      if (kDebugMode && e is _BookmarkRequestFailure) {
        AppUtils.showSnackBar(
          '북마크한 채용공고를 불러오지 못했습니다: ${e.fail.serverFail?.message ?? ''}',
        );
      }
      unawaited(reportError('Job bookmarks failed (${e.runtimeType})', st));
    } finally {
      if (hasError) {
        jobPagingState = jobPagingState.copyWith(
          keys: clearPage ? [] : const Omit(),
          pages: clearPage ? [] : const Omit(),
          error: true,
        );
      }
      jobPagingState = jobPagingState.copyWith(isLoading: false);
    }
  }

  // The shared toggles own the in-flight guard and publish the confirmed
  // result back to this list, which then drops the unbookmarked item.
  Future<void> unbookmarkEvent(Rx<Event> eventRx) =>
      Get.find<HomeViewController>().onBookmarkButtonClick(eventRx);

  Future<void> unbookmarkJob(Rx<JobPosting> jobRx) =>
      Get.find<JobViewController>().onBookmarkButtonClick(jobRx);

  Future<void> unbookmarkVolunteer(Rx<VolunteerProgram> programRx) =>
      VolunteerBookmarks.toggle(programRx, analytics: analytics);

  void openVolunteer(Rx<VolunteerProgram> programRx) =>
      Get.toNamed(Routes.VOLUNTEER_DETAIL, arguments: {'programRx': programRx});

  /// More programs are in the events tab's volunteer list.
  void openVolunteerFeed() {
    MainViewController.showTab(0);
    if (Get.isRegistered<HomeViewController>()) {
      Get.find<HomeViewController>().showVolunteerFeed();
    }
  }

  /// A program bookmarked or let go anywhere in the app.
  void applyVolunteerBookmark(int programId, bool isBookmarked) {
    if (isBookmarked) {
      _volunteersLetGoWhileLoading.remove(programId);
    } else if (isLoadingVolunteers.value) {
      _volunteersLetGoWhileLoading.add(programId);
    }
    final copies = [
      for (final programRx in volunteerPrograms)
        if (programRx.value.id == programId) programRx,
    ];
    for (final programRx in copies) {
      programRx.value = programRx.value.copyWith(isBookmarked: isBookmarked);
    }
    if (!isBookmarked) {
      volunteerPrograms.removeWhere(
        (programRx) => programRx.value.id == programId,
      );
    } else if (copies.isEmpty && isVolunteerTab && _isShowing) {
      unawaited(fetchVolunteerBookmarks());
    }
  }

  void applyEventBookmark(int eventId, bool isBookmarked) {
    if (isBookmarked) {
      _eventsLetGoWhileLoading.remove(eventId);
    } else if (eventPagingState.isLoading) {
      _eventsLetGoWhileLoading.add(eventId);
    }
    final events = eventPagingState.items;
    if (events == null) return;
    final copies = events.where((eventRx) => eventRx.value.id == eventId);
    for (final eventRx in copies) {
      eventRx.value = eventRx.value.copyWith(isBookmarked: isBookmarked);
    }
    if (!isBookmarked) {
      _removeEvent(eventId);
    } else if (copies.isEmpty && isEventTab && _isShowing) {
      unawaited(fetchNextEventPage(clearPage: true));
    }
  }

  void applyJobBookmark(int jobId, bool isBookmarked) {
    if (isBookmarked) {
      _jobsLetGoWhileLoading.remove(jobId);
    } else if (jobPagingState.isLoading) {
      _jobsLetGoWhileLoading.add(jobId);
    }
    final jobs = jobPagingState.items;
    if (jobs == null) return;
    final copies = jobs.where((jobRx) => jobRx.value.id == jobId);
    for (final jobRx in copies) {
      jobRx.value = jobRx.value.copyWith(isBookmarked: isBookmarked);
    }
    if (!isBookmarked) {
      _removeJob(jobId);
    } else if (copies.isEmpty && isJobTab && _isShowing) {
      unawaited(fetchNextJobPage(clearPage: true));
    }
  }

  // A detail screen opened from this tab can bookmark the posting again.
  bool get _isShowing =>
      Get.isRegistered<MainViewController>() &&
      Get.find<MainViewController>().pageIndex.value == _bookmarkPageIndex;

  void openJobDetail(Rx<JobPosting> jobRx) {
    Get.toNamed(Routes.JOB_DETAIL, arguments: {'jobRx': jobRx});
  }

  void _removeEvent(int eventId) {
    final pages = eventPagingState.pages;
    if (pages == null) return;

    eventPagingState = eventPagingState.copyWith(
      pages: pages
          .map(
            (page) =>
                page.where((eventRx) => eventRx.value.id != eventId).toList(),
          )
          .toList(),
    );
    if (eventPagingState.items?.isEmpty == true &&
        pages.any((page) => page.isNotEmpty)) {
      unawaited(fetchNextEventPage());
    }
  }

  void _removeJob(int jobId) {
    final pages = jobPagingState.pages;
    if (pages == null) return;

    jobPagingState = jobPagingState.copyWith(
      pages: pages
          .map(
            (page) => page.where((jobRx) => jobRx.value.id != jobId).toList(),
          )
          .toList(),
    );
    if (jobPagingState.items?.isEmpty == true &&
        pages.any((page) => page.isNotEmpty)) {
      unawaited(fetchNextJobPage());
    }
  }

  String? _nextCursor(
    bool hasNext,
    String? next,
    Set<String> cursors, {
    required bool empty,
  }) {
    if (!hasNext) return null;
    if (empty || next == null || next.trim().isEmpty || !cursors.add(next)) {
      throw const FormatException('Invalid bookmark cursor');
    }
    return next;
  }

  bool _requiresLocalFiltering(JobFilter filter) {
    return JobFilterMatcher.requiresLocalFiltering(filter);
  }
}

class _BookmarkRequestFailure implements Exception {
  final RequestFail fail;

  const _BookmarkRequestFailure(this.fail);
}
