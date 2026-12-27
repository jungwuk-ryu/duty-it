import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/extensions/paging_state_x.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/bookmark_changes.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_bookmarks.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_search.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:synchronized/synchronized.dart';

typedef VolunteerPagingState =
    PagingState<VolunteerSearchStart?, Rx<VolunteerProgram>>;

/// The volunteer list beside events in the events tab. It loads once the
/// person first opens it.
class VolunteerFeedController extends GetxController {
  VolunteerFeedController({FirebaseAuth? auth, this._analytics})
    : _firebaseAuth = auth;

  final FirebaseAuth? _firebaseAuth;
  FirebaseAuth get _auth => _firebaseAuth ?? FirebaseAuth.instance;
  final FirebaseAnalytics? _analytics;
  FirebaseAnalytics get analytics => _analytics ?? FirebaseAnalytics.instance;
  StreamSubscription<User?>? _authSubscription;

  final TextEditingController searchTextEditingController =
      TextEditingController();
  final RxString searchQuery = ''.obs;

  AppSettingsService get _settingsService => Get.find<AppSettingsService>();
  VolunteerFilterService get _filterService =>
      Get.find<VolunteerFilterService>();

  VolunteerFilter get filter => _filterService.filter;

  /// The first of the days ahead, which moves on with the calendar.
  final Rx<DateTime> _today = VolunteerListing.today.obs;
  DateTime get today => _today.value;
  AppLifecycleListener? _backToApp;

  final Rx<VolunteerPagingState> _pagingState = VolunteerPagingState(
    isLoading: true,
  ).obs;
  VolunteerPagingState get pagingState => _pagingState.value;
  set pagingState(VolunteerPagingState state) => _pagingState.value = state;

  final Rx<VolunteerSortingType> _sortingType =
      VolunteerSortingType.deadline.obs;
  VolunteerSortingType get sortingType => _sortingType.value;
  set sortingType(VolunteerSortingType type) {
    _sortingType.value = type;
    _settingsService.volunteerSortingType.value = type.name;
  }

  final Lock _pageFetchLock = Lock();
  int _pageRequestRevision = 0;
  final _bookmarkChanges = BookmarkChanges();
  bool _started = false;

  /// The search the server is asked for: two characters at least.
  String? get searchKeyword =>
      ApiClient.volunteerSearchKeyword(searchQuery.value);

  @override
  void onInit() {
    super.onInit();
    _sortingType.value = VolunteerSortingType.fromName(
      _settingsService.volunteerSortingType.value,
    );

    searchTextEditingController.addListener(() {
      final query = searchTextEditingController.text.trim();
      if (query != searchQuery.value) searchQuery.value = query;
    });

    String? searched;
    debounce(searchQuery, (_) {
      // A single letter searches nothing yet; the list stays as it is.
      final keyword = searchKeyword;
      if (keyword == searched) return;
      searched = keyword;
      if (keyword != null) analytics.logSearch(searchTerm: keyword);
      _reloadIfStarted();
    }, time: const Duration(milliseconds: 500));

    ever(_filterService.filterRx, (_) => _reloadIfStarted());
    ever(_sortingType, (_) => _reloadIfStarted());

    // Cards carry the account's bookmarks.
    var lastUid = _auth.currentUser?.uid;
    _authSubscription = _auth.authStateChanges().listen((user) {
      if (isClosed || lastUid == user?.uid) return;
      lastUid = user?.uid;
      pagingState = VolunteerPagingState(isLoading: true);
      _reloadIfStarted();
    });
    _backToApp = AppLifecycleListener(onResume: followCalendar);
  }

  /// A list left open overnight counts from a day that is over.
  void followCalendar() {
    final today = VolunteerListing.today;
    if (today == _today.value) return;
    _today.value = today;
    // Without those days it is another filter, which reloads the list.
    if (!_filterService.dropPassedDays()) _reloadIfStarted();
  }

  @override
  void onClose() {
    _backToApp?.dispose();
    _authSubscription?.cancel();
    searchTextEditingController.dispose();
    super.onClose();
  }

  /// Loads the first page the first time the list is shown.
  void ensureStarted() {
    if (_started) return;
    _started = true;
    unawaited(fetchNextPage(clearPage: true));
  }

  void _reloadIfStarted() {
    if (_started) unawaited(fetchNextPage(clearPage: true));
  }

  /// Reloads the list while it stays on screen, for a pull to refresh.
  Future<void> refreshFeed() {
    _started = true;
    _today.value = VolunteerListing.today;
    _filterService.dropPassedDays();
    return fetchNextPage(clearPage: true, keepVisible: true);
  }

  Future<void> fetchNextPage({
    bool clearPage = false,
    bool keepVisible = false,
  }) async {
    if (isClosed || (!clearPage && pagingState.isLoading)) return;
    final uid = _auth.currentUser?.uid;
    final revision = clearPage ? ++_pageRequestRevision : _pageRequestRevision;
    // What is on screen is of the conditions before, and a request for more
    // of it may take its time.
    if (clearPage && !keepVisible) {
      pagingState = VolunteerPagingState(isLoading: true);
    }
    await _pageFetchLock.synchronized(() async {
      if (!_isCurrentRequest(uid, revision)) return;
      // A refresh may have shown meanwhile that the list ends here.
      if (!clearPage && !pagingState.hasNextPage) return;
      await _fetchNextPage(
        clearPage: clearPage,
        keepVisible: keepVisible && pagingState.hasFirstPage,
        revision: revision,
        uid: uid,
      );
    });
  }

  // A page asked for before a sign-in or sign-out, or before a newer reload,
  // no longer belongs on screen.
  bool _isCurrentRequest(String? uid, int revision) =>
      !isClosed &&
      revision == _pageRequestRevision &&
      _auth.currentUser?.uid == uid;

  Future<void> _fetchNextPage({
    required bool clearPage,
    required bool keepVisible,
    required int revision,
    required String? uid,
  }) async {
    _bookmarkChanges.restart();
    final previous = pagingState;
    if (keepVisible) {
      pagingState = pagingState.copyWith(error: null, isLoading: false);
    } else {
      pagingState = pagingState.copyWith(
        isLoading: true,
        error: null,
        keys: clearPage ? null : const Omit(),
        pages: clearPage ? null : const Omit(),
      );
    }

    final keys = clearPage ? <VolunteerSearchStart?>[] : [...?pagingState.keys];
    final pages = clearPage
        ? <List<Rx<VolunteerProgram>>>[]
        : [...?pagingState.pages];

    RequestResult<VolunteerStretch>? result;
    try {
      result =
          await VolunteerSearch(
            filter,
            sort: sortingType,
            keyword: searchQuery.value,
          ).load(
            keys.isEmpty ? VolunteerSearch.beginning : keys.last!,
            isCurrent: () => _isCurrentRequest(uid, revision),
            isShown: (id) =>
                pages.any((page) => page.any((shown) => shown.value.id == id)),
          );
    } catch (e, s) {
      FirebaseCrashlytics.instance.recordError(e, s);
    }
    if (!_isCurrentRequest(uid, revision)) return;

    if (result case RequestSuccess(data: (:final programs, :final next))) {
      pagingState = pagingState.copyWith(
        // Each key is where the page after it starts.
        keys: [...keys, next],
        pages: [
          ...pages,
          [
            for (final program in programs)
              _bookmarkChanges.volunteer(program).obs,
          ],
        ],
        hasNextPage: next != null,
        isLoading: false,
        error: null,
      );
      return;
    }

    if (kDebugMode && result is RequestFail) {
      AppUtils.showSnackBar(
        '봉사 목록을 불러오지 못했습니다: ${result.serverFail?.message ?? ''}',
      );
    }
    pagingState = keepVisible
        ? previous.copyWith(isLoading: false)
        : pagingState.copyWith(
            keys: clearPage ? [] : const Omit(),
            pages: clearPage ? [] : const Omit(),
            error: true,
            isLoading: false,
          );
  }

  Future<void> onBookmarkButtonClick(Rx<VolunteerProgram> programRx) =>
      VolunteerBookmarks.toggle(programRx, analytics: analytics);

  void applyVolunteerBookmark(int programId, bool isBookmarked) {
    _bookmarkChanges.add(programId, isBookmarked);
    for (final programRx
        in pagingState.items ?? const <Rx<VolunteerProgram>>[]) {
      if (programRx.value.id != programId) continue;
      programRx.value = programRx.value.copyWith(isBookmarked: isBookmarked);
    }
  }

  void openDetail(Rx<VolunteerProgram> programRx) {
    Get.toNamed(Routes.VOLUNTEER_DETAIL, arguments: {'programRx': programRx});
  }

  void openFilterPage() =>
      Get.toNamed(Routes.VOLUNTEER_FILTER, arguments: searchKeyword);

  void applyFilter(VolunteerFilter filter) =>
      _filterService.updateFilter(filter);

  void resetFilter() => _filterService.resetFilter();
}
