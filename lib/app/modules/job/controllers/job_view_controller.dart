import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/extensions/paging_state_x.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/bookmark_changes.dart';
import 'package:duty_it/app/core/utils/job_listing.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/bookmark/bookmark_verification.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_matcher.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:synchronized/synchronized.dart';

enum JobTab { job, bookmark }

/// A filter and sorting the list was opened with.
typedef JobListConditions = ({JobFilter filter, JobSortingType sort});

/// What the job list asks of the person on its way to their place: the
/// screens live with the views, so tests stand in for them.
abstract interface class NearbyPrompts {
  /// Asks to use their location under the location-based service terms.
  Future<bool> askConsent();

  /// Says why the place could not be used, and how to fix it if they can.
  /// True when the person went to the phone's settings to fix it.
  Future<bool> explain(NearbyLocateFailure reason);
}

class JobViewController extends GetxController {
  JobViewController({FirebaseAuth? auth, NearbyPrompts? nearbyPrompts})
    : _firebaseAuth = auth,
      _givenNearbyPrompts = nearbyPrompts;

  /// How far nearby postings can reach, in km.
  static const List<int> nearbyRadii = [3, 5, 10, 20, 50];

  static const double _pullToRefreshTriggerFraction = 0.25;
  static const int _pageSize = 10;
  static const int _localFilterPageSize = 100;

  final FirebaseAuth? _firebaseAuth;
  FirebaseAuth get _auth => _firebaseAuth ?? FirebaseAuth.instance;
  StreamSubscription<User?>? _authSubscription;

  FirebaseAnalytics get analytics => FirebaseAnalytics.instance;
  final ScrollController scrollController = ScrollController();
  final TextEditingController searchTextEditingController =
      TextEditingController();

  AppSettingsService get _settingsService => Get.find<AppSettingsService>();
  JobFilterService get _filterService => Get.find<JobFilterService>();
  NearbyLocationService get _nearbyService => Get.find<NearbyLocationService>();
  final NearbyPrompts? _givenNearbyPrompts;
  NearbyPrompts get nearbyPrompts =>
      _givenNearbyPrompts ?? Get.find<NearbyPrompts>();

  final Rx<PagingState<String?, Rx<JobPosting>>> _pagingState =
      PagingState<String?, Rx<JobPosting>>(isLoading: true).obs;
  PagingState<String?, Rx<JobPosting>> get pagingState => _pagingState.value;
  set pagingState(PagingState<String?, Rx<JobPosting>> state) =>
      _pagingState.value = state;

  final Rx<JobTab> _selectedTab = JobTab.job.obs;
  JobTab get selectedTab => _selectedTab.value;
  set selectedTab(JobTab tab) {
    if (tab == JobTab.bookmark && !Get.find<AuthService>().isLoggined()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }
    _selectedTab.value = tab;
  }

  /// What a home-screen widget opened the list with. It stands in for the
  /// person's own filter and sorting, which stay as they saved them, until
  /// they go back to those.
  final Rxn<JobListConditions> _openedConditions = Rxn();
  JobListConditions? get openedConditions => _openedConditions.value;

  JobFilter get filter => openedConditions?.filter ?? _filterService.filter;

  bool get hasFilterChanges =>
      openedConditions != null || _filterService.hasFilterChanges();

  final Rx<JobSortingType> _sortingType = Rx(JobSortingType.latest);
  JobSortingType get sortingType {
    if (openedConditions case (:final sort, filter: _)) return sort;
    final sort = _sortingType.value;
    return sort.needsLocation && !isNearby ? _savedSorting : sort;
  }

  set sortingType(JobSortingType type) {
    if (openedConditions case (:final filter, sort: _)) {
      if (type.needsLocation) return;
      _openedConditions.value = (filter: filter, sort: type);
      return;
    }
    if (type.needsLocation && !isNearby) {
      // Sorting by distance starts with finding where the person is.
      turnOnNearby();
      return;
    }
    _sortingType.value = type;
    // Distance only means something while the place is known, so the list
    // opens next time in the order chosen before.
    if (!type.needsLocation) _settingsService.jobSortingType.value = type.name;
  }

  /// The order kept for the list without the phone's place.
  JobSortingType get _savedSorting {
    final saved = JobSortingType.fromName(
      _settingsService.jobSortingType.value,
    );
    return saved.needsLocation ? JobSortingType.latest : saved;
  }

  /// Where the list measures distance from, while the person has nearby on.
  /// It lives only here, in memory, and goes when they turn nearby off.
  final Rxn<NearbyOrigin> _nearbyOrigin = Rxn();
  NearbyOrigin? get nearbyOrigin => _nearbyOrigin.value;
  bool get isNearby => nearbyOrigin != null;

  /// Postings on screen are measured from the phone's place.
  bool get showsNearby =>
      isNearby && openedConditions == null && selectedTab == JobTab.job;

  final RxBool _locating = false.obs;
  int _nearbyRevision = 0;

  /// A filter opened with a copy of the current place must drop it too.
  Worker onNearbyDisabled(VoidCallback callback) =>
      ever(_nearbyOrigin, (place) {
        if (place == null) callback();
      });

  /// The phone is being asked where it is.
  bool get isLocating => _locating.value;

  final RxInt _nearbyRadiusKm = 0.obs;

  /// How far nearby postings reach, or null for any distance.
  int? get nearbyRadiusKm =>
      _nearbyRadiusKm.value == 0 ? null : _nearbyRadiusKm.value;

  final RxString searchQuery = ''.obs;

  /// The search the list was last loaded for. A search cleared on the way to
  /// another list, which loads at once, needs no loading of its own.
  String _loadedQuery = '';
  final Lock _pageFetchLock = Lock();
  int _pageRequestRevision = 0;
  final Set<int> _bookmarkRequests = {};
  final _bookmarkChanges = BookmarkChanges();
  final RxBool _hasNewNotification = false.obs;
  bool get hasNewNotification => _hasNewNotification.value;
  final Rx<RefreshIndicatorStatus?> _refreshIndicatorStatus =
      Rx<RefreshIndicatorStatus?>(null);
  final RxBool _isPullToRefreshing = false.obs;
  final RxDouble _pullToRefreshProgress = 0.0.obs;
  double get pullToRefreshProgress => _pullToRefreshProgress.value;
  double _pullDragOffset = 0.0;

  bool get shouldShowRefreshIndicator {
    if (_isPullToRefreshing.value) return true;

    switch (_refreshIndicatorStatus.value) {
      case RefreshIndicatorStatus.drag:
      case RefreshIndicatorStatus.armed:
      case RefreshIndicatorStatus.snap:
        return true;
      case RefreshIndicatorStatus.refresh:
      case RefreshIndicatorStatus.done:
      case RefreshIndicatorStatus.canceled:
      case null:
        return false;
    }
  }

  bool get isPullToRefreshing => _isPullToRefreshing.value;

  @override
  void onInit() {
    super.onInit();
    _sortingType.value = _savedSorting;
    final radius = _settingsService.jobNearbyRadiusKm.value;
    _nearbyRadiusKm.value = nearbyRadii.contains(radius) ? radius : 0;
    // Withdrawing consent in the settings ends the use of the place at once.
    ever(_settingsService.locationConsent.rxValue, (_) {
      if (!_nearbyService.hasConsent) turnOffNearby();
    });

    searchTextEditingController.addListener(() {
      final query = searchTextEditingController.text.trim();
      if (query != searchQuery.value) searchQuery.value = query;
    });

    debounce(searchQuery, (_) async {
      if (searchQuery.value == _loadedQuery) return;
      _loadedQuery = searchQuery.value;
      analytics.logSearch(searchTerm: searchQuery.value);
      await fetchNextPage(clearPage: true);
    }, time: const Duration(milliseconds: 500));

    ever(_selectedTab, (_) async {
      HapticFeedback.lightImpact();
      await fetchNextPage(clearPage: true);
    });

    ever(_filterService.filterRx, (_) {
      // A filter just applied takes over from the widget's.
      if (openedConditions != null) {
        returnToOwnFilter();
      } else {
        fetchNextPage(clearPage: true);
      }
    });
    ever(_sortingType, (_) => fetchNextPage(clearPage: true));
    ever(_openedConditions, (_) => fetchNextPage(clearPage: true));

    // Postings carry the account's bookmarks, so a login or logout under
    // this screen reloads them.
    var lastUid = _auth.currentUser?.uid;
    _authSubscription = _auth.authStateChanges().listen((user) {
      if (isClosed || lastUid == user?.uid) return;
      lastUid = user?.uid;
      _hasNewNotification.value = false;
      if (selectedTab == JobTab.bookmark) {
        selectedTab = JobTab.job;
      } else {
        fetchNextPage(clearPage: true);
      }
      checkNewNotification();
    });

    checkNewNotification();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A widget that opened the app has asked for its own list already.
      if (_pageRequestRevision == 0) fetchNextPage(clearPage: true);
    });
  }

  @override
  void onClose() {
    _authSubscription?.cancel();
    _backFromSettings?.dispose();
    searchTextEditingController.dispose();
    scrollController.dispose();
    super.onClose();
  }

  /// Shows the whole list under [conditions] for now.
  void openWith(JobListConditions conditions) {
    _loaded = null;
    searchTextEditingController.clear();
    if (selectedTab != JobTab.job) selectedTab = JobTab.job;
    if (openedConditions == conditions) {
      fetchNextPage(clearPage: true);
    } else {
      _openedConditions.value = conditions;
    }
    if (scrollController.hasClients) scrollController.jumpTo(0);
  }

  void returnToOwnFilter() {
    if (openedConditions != null) _openedConditions.value = null;
  }

  /// Nobody has said yet whom the list is for.
  bool get asksCareer =>
      !_settingsService.jobCareerAnswered.value &&
      filter.careerFilters.isEmpty &&
      openedConditions == null &&
      selectedTab == JobTab.job &&
      searchQuery.isEmpty;

  /// Shows the postings for nurses with [careers], or all of them if empty.
  /// An answer in a list a widget opened is for that list alone.
  void answerCareer(Set<JobCareerFilter> careers) {
    if (openedConditions == null) {
      _settingsService.jobCareerAnswered.value = true;
    }
    if (!setEquals(careers, filter.careerFilters)) {
      applyFilter(filter.copyWith(careerFilters: careers));
    }
  }

  /// Hospitals recruiting new nurses are worth a look above the whole list,
  /// not above what someone has searched for or a list for the experienced.
  bool get showsRecruitments =>
      selectedTab == JobTab.job &&
      openedConditions == null &&
      !isNearby &&
      searchQuery.isEmpty &&
      (filter.careerFilters.isEmpty ||
          filter.careerFilters.any((career) => !career.isExperienced));

  /// Changes the list's conditions from the page itself. In a list a widget
  /// opened that is for now, like the rest of its conditions.
  void applyFilter(JobFilter next) {
    if (openedConditions case (:final sort, filter: _)) {
      _openedConditions.value = (filter: next, sort: sort);
    } else {
      _filterService.updateFilter(next);
    }
  }

  /// Shows postings nearest to where the phone is: asks the person to agree
  /// to the use of their location the first time, then the phone for its
  /// place. Turned on already, it finds the place again and keeps the order.
  Future<void> turnOnNearby() async {
    if (_locating.value || isClosed) return;
    final service = _nearbyService;
    final revision = ++_nearbyRevision;
    bool current() => !isClosed && revision == _nearbyRevision;
    if (!service.hasConsent) {
      if (!await nearbyPrompts.askConsent() || !current()) return;
      service.giveConsent();
    }
    _locating.value = true;
    final NearbyLocateResult result;
    try {
      result = await service.locate();
    } finally {
      if (!isClosed) _locating.value = false;
    }
    if (!current() || !service.hasConsent) return;
    switch (result) {
      case NearbyLocated(:final origin):
        HapticFeedback.selectionClick();
        _showNearby(
          origin,
          sort: isNearby ? _sortingType.value : JobSortingType.nearest,
        );
      case NearbyNotLocated(:final reason):
        if (await nearbyPrompts.explain(reason) &&
            current() &&
            service.hasConsent) {
          _turnOnWhenBackFromSettings();
        }
    }
  }

  /// Waits for the person to come back from the phone's settings, and shows
  /// nearby postings at once if they let the app use location there.
  void _turnOnWhenBackFromSettings() {
    _backFromSettings?.dispose();
    // Opening the settings may already have sent the app away.
    final now = WidgetsBinding.instance.lifecycleState;
    var left = now != null && now != AppLifecycleState.resumed;
    late final AppLifecycleListener listener;
    listener = AppLifecycleListener(
      onHide: () => left = true,
      onResume: () {
        if (!left) return;
        _backFromSettings = null;
        scheduleMicrotask(listener.dispose);
        _turnOnIfAllowedNow();
      },
    );
    _backFromSettings = listener;
  }

  AppLifecycleListener? _backFromSettings;

  Future<void> _turnOnIfAllowedNow() async {
    if (isClosed || isNearby || !_nearbyService.hasConsent) return;
    final revision = _nearbyRevision;
    if (await _nearbyService.canLocateWithoutAsking() &&
        !isClosed &&
        revision == _nearbyRevision &&
        _nearbyService.hasConsent) {
      await turnOnNearby();
    }
  }

  /// Every posting: no filter, and no distance. In a list a widget opened
  /// that is for now, and leaves the person's own filter alone.
  void showEverything() {
    if (openedConditions == null) turnOffNearby();
    applyFilter(const JobFilter());
  }

  /// Back to the whole list in the order it had before.
  void turnOffNearby() {
    // This also cancels an initial fix that has not produced an origin yet.
    _nearbyRevision++;
    _backFromSettings?.dispose();
    _backFromSettings = null;
    if (!isNearby) return;
    _showNearby(
      null,
      sort: _sortingType.value.needsLocation
          ? _savedSorting
          : _sortingType.value,
    );
  }

  /// Keeps nearby postings within [km], or at any distance when null.
  void setNearbyRadius(int? km) {
    final value = km ?? 0;
    if (_nearbyRadiusKm.value == value) return;
    _nearbyRadiusKm.value = value;
    _settingsService.jobNearbyRadiusKm.value = value;
    if (!isNearby) return;
    if (scrollController.hasClients) scrollController.jumpTo(0);
    fetchNextPage(clearPage: true);
  }

  /// The next distance out, for a radius that found nothing.
  int? get widerNearbyRadius {
    final radius = nearbyRadiusKm;
    if (radius == null) return null;
    for (final km in nearbyRadii) {
      if (km > radius) return km;
    }
    return null;
  }

  void _showNearby(NearbyOrigin? origin, {required JobSortingType sort}) {
    _nearbyOrigin.value = origin;
    if (scrollController.hasClients) scrollController.jumpTo(0);
    if (_sortingType.value == sort) {
      fetchNextPage(clearPage: true);
    } else {
      // The sorting's own listener reloads the list.
      _sortingType.value = sort;
    }
  }

  /// Asks the phone again quietly, keeping the place it had if it cannot.
  Future<void> _refreshNearby() async {
    if (!isNearby || _locating.value || !_nearbyService.hasConsent) return;
    final revision = _nearbyRevision;
    _locating.value = true;
    try {
      final result = await _nearbyService.locate();
      if (isClosed ||
          revision != _nearbyRevision ||
          !_nearbyService.hasConsent) {
        return;
      }
      if (result case NearbyLocated(:final origin) when isNearby) {
        _nearbyOrigin.value = origin;
      }
    } finally {
      if (!isClosed) _locating.value = false;
    }
  }

  void updateRefreshIndicatorStatus(RefreshIndicatorStatus? status) {
    _refreshIndicatorStatus.value = status;

    switch (status) {
      case RefreshIndicatorStatus.armed:
      case RefreshIndicatorStatus.snap:
      case RefreshIndicatorStatus.refresh:
        _pullToRefreshProgress.value = 1.0;
      case RefreshIndicatorStatus.done:
      case RefreshIndicatorStatus.canceled:
      case null:
        _resetPullToRefreshProgress();
      case RefreshIndicatorStatus.drag:
        break;
    }
  }

  Future<void> onPullToRefresh() async {
    _isPullToRefreshing.value = true;
    _pullToRefreshProgress.value = 1.0;
    try {
      if (showsNearby) await _refreshNearby();
      await fetchNextPage(clearPage: true);
      await checkNewNotification();
    } finally {
      _isPullToRefreshing.value = false;
      _refreshIndicatorStatus.value = null;
      _resetPullToRefreshProgress();
    }
  }

  bool onPullToRefreshScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;

    final status = _refreshIndicatorStatus.value;
    final isTrackingPull =
        status == RefreshIndicatorStatus.drag ||
        status == RefreshIndicatorStatus.armed;

    if (notification is ScrollStartNotification &&
        notification.dragDetails != null &&
        notification.metrics.extentBefore == 0.0) {
      _pullDragOffset = 0.0;
      _pullToRefreshProgress.value = 0.0;
      return false;
    }

    if (!isTrackingPull) return false;

    if (notification is ScrollUpdateNotification) {
      if (notification.metrics.axisDirection == AxisDirection.down) {
        _pullDragOffset -= notification.scrollDelta ?? 0.0;
      } else if (notification.metrics.axisDirection == AxisDirection.up) {
        _pullDragOffset += notification.scrollDelta ?? 0.0;
      }
      _updatePullToRefreshProgress(notification.metrics.viewportDimension);
    } else if (notification is OverscrollNotification) {
      if (notification.metrics.axisDirection == AxisDirection.down) {
        _pullDragOffset -= notification.overscroll;
      } else if (notification.metrics.axisDirection == AxisDirection.up) {
        _pullDragOffset += notification.overscroll;
      }
      _updatePullToRefreshProgress(notification.metrics.viewportDimension);
    }

    return false;
  }

  void _updatePullToRefreshProgress(double viewportDimension) {
    if (viewportDimension <= 0) return;

    final progress =
        (_pullDragOffset / (viewportDimension * _pullToRefreshTriggerFraction))
            .clamp(0.0, 1.0)
            .toDouble();

    _pullToRefreshProgress.value = progress;
  }

  void _resetPullToRefreshProgress() {
    _pullDragOffset = 0.0;
    _pullToRefreshProgress.value = 0.0;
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
    if (notiList.isEmpty) {
      _hasNewNotification.value = false;
      return;
    }

    _hasNewNotification.value = !notiList.first.isRead;
  }

  void scrollUpJobList() {
    if (!scrollController.hasClients) return;
    scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.ease,
    );
  }

  Future<void> fetchNextPage({bool clearPage = false}) async {
    if (isClosed || (!clearPage && pagingState.isLoading)) return;
    final uid = _auth.currentUser?.uid;
    final revision = clearPage ? ++_pageRequestRevision : _pageRequestRevision;
    await _pageFetchLock.synchronized(() async {
      if (!_isCurrentRequest(uid, revision)) return;
      // A refresh may have shown meanwhile that the list ends here.
      if (!clearPage && !pagingState.hasNextPage) return;
      await _fetchNextPage(clearPage: clearPage, revision: revision, uid: uid);
    });
  }

  // A page asked for before a sign-in or sign-out, a newer reload, or the
  // app resetting on logout no longer belongs on screen: it is dropped
  // rather than shown or reported as a failure.
  bool _isCurrentRequest(String? uid, int revision) =>
      !isClosed &&
      revision == _pageRequestRevision &&
      _auth.currentUser?.uid == uid;

  Future<void> _fetchNextPage({
    required bool clearPage,
    required int revision,
    required String? uid,
  }) async {
    if (clearPage) {
      _loaded = null;
      _loadedQuery = searchQuery.value;
    }
    _bookmarkChanges.restart();
    final previousPagingState = pagingState;
    final preserveVisibleItems =
        clearPage && _isPullToRefreshing.value && pagingState.hasFirstPage;

    if (preserveVisibleItems) {
      pagingState = pagingState.copyWith(error: null, isLoading: false);
    } else {
      pagingState = pagingState.copyWith(
        isLoading: true,
        hasNextPage: true,
        error: null,
        keys: clearPage ? null : const Omit(),
        pages: clearPage ? null : const Omit(),
      );
    }

    final filter = this.filter;
    final origin = showsNearby ? nearbyOrigin : null;
    final sort = sortingType;
    final askedAt = DateTime.now();
    final currentKeys = clearPage
        ? <String?>[]
        : List<String?>.from(pagingState.keys ?? const <String?>[]);
    final currentPages = clearPage
        ? <List<Rx<JobPosting>>>[]
        : List<List<Rx<JobPosting>>>.from(
            pagingState.pages ?? const <List<Rx<JobPosting>>>[],
          );
    final pageKey = currentKeys.isEmpty ? null : currentKeys.last;

    bool hasError = false;

    try {
      final apiClient = Get.find<ApiClient>();
      final cursors = currentKeys.whereType<String>().toSet();
      var nextCursor = pageKey;
      var guestFallback = false;
      final jobs = <JobPosting>[];
      final localFilter = JobFilterMatcher.localOnlyFilter(filter);
      final requiresLocalFiltering = _requiresLocalFiltering(localFilter);
      final requestSize = requiresLocalFiltering
          ? _localFilterPageSize
          : _pageSize;

      do {
        final reqResult = await apiClient.getJobPostings(
          bookmarked: selectedTab == JobTab.bookmark,
          cursor: nextCursor,
          size: requestSize,
          field: sort.needsLocation && origin == null
              ? JobSortingType.latest.field
              : sort.field,
          searchKeyword: _loadedQuery.isEmpty ? null : _loadedQuery,
          workRegions: filter.workRegions.toList(growable: false),
          employmentTypes: filter.employmentTypes.toList(growable: false),
          origin: origin,
          radiusKm: origin == null ? null : nearbyRadiusKm,
        );
        if (!_isCurrentRequest(uid, revision)) return;

        if (reqResult is! RequestSuccess<JobPostingsResponse>) {
          throw _JobPostingRequestFailure(reqResult as RequestFail);
        }

        final response = reqResult.data;
        guestFallback = reqResult.guestFallback;
        final pageInfo = response.pageInfo;
        nextCursor = pageInfo.hasNext ? pageInfo.nextCursor : null;
        // Local filters can skip multiple pages in one call. A missing or
        // cyclic cursor would restart the search and hold the fetch lock.
        if (pageInfo.hasNext &&
            (response.jobs.isEmpty ||
                nextCursor == null ||
                nextCursor.trim().isEmpty ||
                !cursors.add(nextCursor))) {
          hasError = true;
          return;
        }
        for (final (index, job) in response.jobs.indexed) {
          if (index > 0 && index % JobListing.perFrame == 0) {
            await Future<void>.delayed(Duration.zero);
            if (!_isCurrentRequest(uid, revision)) return;
          }
          if (JobFilterMatcher.matches(job, localFilter)) jobs.add(job);
        }
      } while (jobs.isEmpty && nextCursor != null && requiresLocalFiltering);

      if (!hasError) {
        pagingState = pagingState.copyWith(
          keys: [...currentKeys, nextCursor],
          pages: [
            ...currentPages,
            [for (final job in jobs) Rx(_bookmarkChanges.job(job))],
          ],
          hasNextPage: nextCursor != null,
        );
        // GetX retains the original Rx objects when a pull-to-refresh
        // returns identical postings. Update the copies actually on screen.
        for (final job in pagingState.pages!.last) {
          job.needsBookmarkRefresh = guestFallback;
        }
        if (clearPage) {
          // Nearby leaves out postings far off or not yet placed.
          if (_loadedQuery.isEmpty &&
              searchQuery.isEmpty &&
              selectedTab == JobTab.job &&
              origin == null) {
            _loaded = (at: askedAt, filter: filter);
          }
          reportSeen();
        }
      }
    } catch (e, s) {
      hasError = true;
      if (kDebugMode && e is _JobPostingRequestFailure) {
        AppUtils.showSnackBar(
          '채용 목록을 불러오지 못했습니다: ${e.fail.serverFail?.message ?? ''}',
        );
      }
      if (kDebugMode) {
        print(e.toString() + s.toString());
      }
      unawaited(reportError('Job page failed (${e.runtimeType})', s));
    } finally {
      if (_isCurrentRequest(uid, revision)) {
        if (hasError) {
          if (preserveVisibleItems) {
            pagingState = previousPagingState.copyWith(
              error: previousPagingState.error,
            );
          } else {
            pagingState = pagingState.copyWith(
              keys: clearPage ? [] : const Omit(),
              pages: clearPage ? [] : const Omit(),
              error: true,
            );
          }
        }

        pagingState = pagingState.copyWith(isLoading: false);
      }
    }
  }

  /// When the list on screen was asked for and under what filter, unless a
  /// search leaves some of it out.
  ({DateTime at, JobFilter filter})? _loaded;

  /// The postings on screen are no longer new to the home-screen widgets.
  void reportSeen() {
    final loaded = _loaded;
    if (loaded == null ||
        !Get.isRegistered<MainViewController>() ||
        Get.find<MainViewController>().pageIndex.value != 1) {
      return;
    }
    HomeWidgetService.current?.jobsSeen(loaded.filter, at: loaded.at);
  }

  Future<void> onBookmarkButtonClick(Rx<JobPosting> jobRx) async {
    final id = jobRx.value.id;
    // The list, detail menu, and bottom bar can all toggle the same posting.
    if (!_bookmarkRequests.add(id)) return;
    try {
      if (!Get.find<AuthService>().isLoggined()) {
        Get.toNamed(Routes.LOGIN);
        return;
      }

      final initialUser = await _ensureAppUserLoaded();
      if (initialUser == null || isClosed || !jobRx.canToggleBookmark()) return;

      final job = jobRx.value;
      jobRx.value = job.copyWith(isBookmarked: !job.isBookmarked);

      final result = await Get.find<ApiClient>().toggleJobBookmark(job.id);
      // The detail screen may have replaced the posting while this was pending.
      if (result is RequestSuccess<bool>) {
        jobRx.value = jobRx.value.copyWith(isBookmarked: result.data);
        BookmarkSync.job(id, result.data);
        if (selectedTab == JobTab.bookmark && !result.data) {
          await fetchNextPage(clearPage: true);
        }
        return;
      }

      jobRx.value = jobRx.value.copyWith(isBookmarked: job.isBookmarked);
      AppUtils.showSnackBar(
        (result as RequestFail).serverFail?.message ?? '북마크를 수정하지 못했습니다.',
      );
    } finally {
      _bookmarkRequests.remove(id);
    }
  }

  void applyJobBookmark(int jobId, bool isBookmarked) {
    _bookmarkChanges.add(jobId, isBookmarked);
    for (final jobRx in pagingState.items ?? const <Rx<JobPosting>>[]) {
      if (jobRx.value.id != jobId) continue;
      jobRx.value = jobRx.value.copyWith(isBookmarked: isBookmarked);
    }
  }

  Future<AppUser?> _ensureAppUserLoaded() async {
    final user = await Get.find<AuthService>().ensureAppUserLoaded();
    if (user != null) return user;

    AppUtils.showSnackBar('사용자 정보를 불러오지 못했어요. 다시 시도해 주세요.');
    return null;
  }

  Future<void> openNotificationsPage() async {
    await Get.toNamed(Routes.NOTIFICATIONS);
    checkNewNotification();
  }

  void openJobDetail(Rx<JobPosting> jobRx) {
    Get.toNamed(Routes.JOB_DETAIL, arguments: {'jobRx': jobRx});
  }

  /// Starts from what the list shows. Applying it, changed or not, makes it
  /// the person's own filter.
  Future<void> openJobFilterPage() async {
    final opened = openedConditions?.filter;
    final applied = await Get.toNamed(
      Routes.JOB_FILTER,
      arguments: JobFilterScope(
        opened: opened,
        // A widget's list has no place to measure from, so only the list's
        // own filter offers a distance.
        distance: opened != null
            ? null
            : JobFilterDistance(
                nearby: isNearby,
                radiusKm: isNearby ? nearbyRadiusKm : null,
              ),
        origin: showsNearby ? nearbyOrigin : null,
        searchKeyword: searchQuery.isEmpty ? null : searchQuery.value,
        isBookmarks: selectedTab == JobTab.bookmark,
      ),
    );
    if (isClosed) return;
    if (applied == true) {
      returnToOwnFilter();
      // The page had no distance to show, so none may be left on.
      turnOffNearby();
    }
    if (applied is JobFilterDistance) applyFilterDistance(applied);
  }

  /// Takes the distance picked on the filter page: a radius picked while
  /// nearby is off turns it on, asking for the place as the chip does.
  void applyFilterDistance(JobFilterDistance picked) {
    final radius = picked.radiusKm;
    if (radius == (isNearby ? nearbyRadiusKm : null)) return;
    setNearbyRadius(radius);
    if (!isNearby && radius != null) turnOnNearby();
  }

  bool _requiresLocalFiltering(JobFilter filter) {
    return JobFilterMatcher.requiresLocalFiltering(filter);
  }
}

class _JobPostingRequestFailure implements Exception {
  final RequestFail fail;

  const _JobPostingRequestFailure(this.fail);
}
