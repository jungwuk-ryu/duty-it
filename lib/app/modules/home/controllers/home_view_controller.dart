import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/extensions/paging_state_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/bookmark_changes.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/bookmark/bookmark_verification.dart';
import 'package:duty_it/app/modules/home/cache/home_view_cache.dart';
import 'package:duty_it/app/modules/home/widgets/event_card.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/event/app_event_service.dart';
import 'package:duty_it/app/services/event/events/event_bookmark_event.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:synchronized/synchronized.dart';

enum HomeTab { event, bookmark }

/// The lists the events tab switches between.
enum HomeFeed {
  event('행사'),
  volunteer('봉사');

  const HomeFeed(this.title);

  final String title;

  static HomeFeed fromName(String? name) =>
      values.firstWhere((feed) => feed.name == name, orElse: () => event);
}

class HomeViewController extends GetxController {
  static const double _pullToRefreshTriggerFraction = 0.25;

  final HomeViewCache _cache;
  final FirebaseAnalytics analytics;

  HomeViewController({
    FirebaseAnalytics? analytics,
    FirebaseAuth? auth,
    HomeViewCache? cache,
  }) : _cache = cache ?? HomeViewCache(),
       analytics = analytics ?? FirebaseAnalytics.instance,
       _firebaseAuth = auth;

  final FirebaseAuth? _firebaseAuth;
  FirebaseAuth get _auth => _firebaseAuth ?? FirebaseAuth.instance;
  StreamSubscription<User?>? _authSubscription;
  final ScrollController scrollController = ScrollController();
  final Set<int> _bookmarkRequests = {};
  final _bookmarkChanges = BookmarkChanges();

  bool loadEventListFromCache = true;

  AppSettingsService get _settingsService => Get.find<AppSettingsService>();
  AppEventService get _eventService => Get.find<AppEventService>();

  final Rx<PagingState<String?, EventCard>> _pagingState =
      PagingState<String?, EventCard>(isLoading: true).obs;
  PagingState<String?, EventCard> get pagingState => _pagingState.value;
  set pagingState(state) => _pagingState.value = state;

  final Rx<HomeTab> _selectedTab = HomeTab.event.obs;
  set selectedTab(HomeTab tab) {
    if (tab != HomeTab.event && !Get.find<AuthService>().isLoggined()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }
    _selectedTab.value = tab;
  }

  HomeTab get selectedTab => _selectedTab.value;

  final Rx<HomeFeed> _feed = HomeFeed.event.obs;

  /// The list the tab shows. It stays as the person left it.
  HomeFeed get feed => _feed.value;
  set feed(HomeFeed value) => _showFeed(value, picked: true);

  // Picked in the tabs, or opened from elsewhere in the app.
  void _showFeed(HomeFeed value, {required bool picked}) {
    if (_feed.value == value) return;
    _feed.value = value;
    _settingsService.homeFeed.value = value.name;
    if (picked) {
      HapticFeedback.selectionClick();
      analytics.logEvent(
        name: 'home_feed_selected',
        parameters: {'feed': value.name},
      );
    }
    _startShownFeed();
  }

  /// Opens the volunteer list from a bookmark, an alert or a push.
  void showVolunteerFeed() {
    _selectedTab.value = HomeTab.event;
    _showFeed(HomeFeed.volunteer, picked: false);
    _startShownFeed();
    scrollUpEventList();
  }

  VolunteerFeedController? get _volunteerFeed =>
      Get.isRegistered<VolunteerFeedController>()
      ? Get.find<VolunteerFeedController>()
      : null;

  // The volunteer list loads when it is first shown, not with the app.
  void _startShownFeed() {
    if (feed == HomeFeed.volunteer) _volunteerFeed?.ensureStarted();
  }

  final Rx<EventSortingType> _sortingType = Rx(EventSortingType.latest);
  EventSortingType get sortingType => _sortingType.value;
  set sortingType(EventSortingType type) {
    _sortingType.value = type;
    _settingsService.eventSortingType.value = type.name;
  }

  final TextEditingController searchTextEditingController =
      TextEditingController();
  final RxString searchQuery = RxString('');

  /// The search the list was last loaded for. A search cleared on the way to
  /// a host's events, which load at once, needs no loading of its own.
  String _loadedQuery = '';

  final Lock _pageFetchLock = Lock();
  int _pageRequestRevision = 0;
  bool _updatingHostFilter = false;
  bool onlyFinishedMode = false;

  final RxBool _hasNewNotification = RxBool(false);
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

  WidgetsBinding get binding => WidgetsBinding.instance;
  bool get isForeground => binding.lifecycleState == AppLifecycleState.resumed;

  @override
  void onInit() {
    super.onInit();
    _sortingType.value = EventSortingType.fromName(
      _settingsService.eventSortingType.value,
    );
    _feed.value = HomeFeed.fromName(_settingsService.homeFeed.value);

    searchTextEditingController.addListener(() {
      final query = searchTextEditingController.text.trim();
      if (query != searchQuery.value) searchQuery.value = query;
    });

    debounce(searchQuery, (v) async {
      if (searchQuery.value == _loadedQuery) return;
      _loadedQuery = searchQuery.value;
      analytics.logSearch(searchTerm: searchQuery.value);
      await fetchNextPage(clearPage: true);
    }, time: Duration(milliseconds: 500));

    ever(_selectedTab, (_) async {
      if (_updatingHostFilter) return;
      HapticFeedback.lightImpact();
      await fetchNextPage(clearPage: true);
    });

    ever(Get.find<SearchFilterService>().filterRx, (v) {
      if (!_updatingHostFilter) fetchNextPage(clearPage: true);
    });

    ever(_sortingType, (v) => fetchNextPage(clearPage: true));

    var lastUid = _auth.currentUser?.uid;
    _authSubscription = _auth.authStateChanges().listen((user) {
      if (isClosed || lastUid == user?.uid) return;
      lastUid = user?.uid;
      loadEventListFromCache = true;
      pagingState = PagingState<String?, EventCard>(isLoading: true);
      _hasNewNotification.value = false;
      if (selectedTab == HomeTab.bookmark) {
        selectedTab = HomeTab.event;
      } else {
        fetchNextPage(clearPage: true);
      }
      checkNewNotification();
    });

    checkNewNotification();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      fetchNextPage(clearPage: true);
      _startShownFeed();
    });
  }

  @override
  void onClose() {
    _authSubscription?.cancel();
    searchTextEditingController.dispose();
    scrollController.dispose();
    super.onClose();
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
      final volunteerFeed = _volunteerFeed;
      if (feed == HomeFeed.volunteer && volunteerFeed != null) {
        await volunteerFeed.refreshFeed();
      } else {
        await fetchNextPage(clearPage: true);
      }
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
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      _hasNewNotification.value = false;
      return;
    }

    var api = Get.find<ApiClient>();
    RequestResult<List<AppNotification>> result = await api.getNotificationList(
      0,
      size: 1,
    );
    if (isClosed || _auth.currentUser?.uid != uid || result is RequestFail) {
      return;
    }

    List<AppNotification> notiList = (result as RequestSuccess).data;
    if (notiList.isEmpty) {
      _hasNewNotification.value = false;
      return;
    }

    AppNotification noti = notiList.first;
    _hasNewNotification.value = !noti.isRead;
  }

  void scrollUpEventList() {
    if (!scrollController.hasClients) return;
    scrollController.animateTo(
      0,
      duration: Duration(milliseconds: 300),
      curve: Curves.ease,
    );
  }

  void showHostEvents(Host host) {
    if (host.id <= 0) return;

    _updatingHostFilter = true;
    try {
      loadEventListFromCache = false;
      searchTextEditingController.clear();
      searchQuery.value = '';
      _selectedTab.value = HomeTab.event;
      _showFeed(HomeFeed.event, picked: false);
      Get.find<SearchFilterService>().updateFilter(SearchFilter(host: host));
      pagingState = PagingState<String?, EventCard>(isLoading: true);
    } finally {
      _updatingHostFilter = false;
    }
    scrollUpEventList();
    unawaited(fetchNextPage(clearPage: true));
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

  bool _isCurrentRequest(String? uid, int revision) =>
      !isClosed &&
      revision == _pageRequestRevision &&
      _auth.currentUser?.uid == uid;

  Future<void> _fetchNextPage({
    required bool clearPage,
    required int revision,
    required String? uid,
  }) async {
    final sfService = Get.find<SearchFilterService>();
    final query = searchQuery.value;
    // A search can be cleared before the debounced replacement request.
    // Only a request that started on the default feed may replace its cache.
    final defaultFeed =
        clearPage &&
        query.isEmpty &&
        selectedTab == HomeTab.event &&
        !sfService.hasFilterChanges();
    final loadCache = loadEventListFromCache && defaultFeed;
    loadEventListFromCache = false;
    if (clearPage) _loadedQuery = query;
    _bookmarkChanges.restart();

    final previousPagingState = pagingState;
    final preserveVisibleItems =
        clearPage && _isPullToRefreshing.value && pagingState.hasFirstPage;

    // Update paging state
    if (preserveVisibleItems) {
      pagingState = pagingState.copyWith(error: null, isLoading: false);
    } else {
      pagingState = pagingState.copyWith(
        isLoading: true,
        error: null,
        keys: clearPage ? null : const Omit(),
        pages: clearPage ? null : const Omit(),
      );
    }

    // set params
    const int size = 5;
    var filter = sfService.filter;
    // Volunteering is listed beside events, so events leave it out.
    final types = sfService.feedTypeQuery;
    final List<String?> currentKeys = clearPage
        ? <String?>[]
        : List<String?>.from(pagingState.keys ?? const <String?>[]);
    final List<List<EventCard>> currentPages = clearPage
        ? <List<EventCard>>[]
        : List<List<EventCard>>.from(
            pagingState.pages ?? const <List<EventCard>>[],
          );
    String? pageKey = currentKeys.isEmpty ? null : currentKeys.last;
    int? hostId = sfService.filter.host?.id;

    // The phase changes only along with the cursor: a refresh that fails
    // leaves both as they were.
    var onlyFinished = !clearPage && onlyFinishedMode;
    if (!onlyFinished) {
      if (pageKey == null && filter.includeFinished && currentKeys.isNotEmpty) {
        onlyFinished = true;
      }
    }

    if (loadCache) {
      try {
        var cachedResponse = _cache.getEvents(uid);
        if (cachedResponse != null) {
          pagingState = pagingState.copyWith(
            keys: [
              ...pagingState.keys ?? [],
              cachedResponse.pageInfo.nextCursor,
            ],
            pages: [
              // A page saved before volunteering moved out of events.
              [
                for (final event in cachedResponse.events)
                  if (event.eventTypeCode != EventType.VOLUNTEER.name)
                    EventCard(
                      eventRx: Rx(event)..needsBookmarkRefresh = uid != null,
                    ),
              ],
            ],
            hasNextPage: false,
            isLoading: true,
          );
        }
      } catch (e, s) {
        unawaited(
          reportError('Home preview read failed (${e.runtimeType})', s),
        );
      }
    }

    // request
    analytics.logEvent(
      name: 'fetch_events_page',
      parameters: {'clear_page': "$clearPage"},
    );
    bool hasError = false;
    try {
      var apiClient = Get.find<ApiClient>();
      Future<RequestResult<EventsResponse>> requestPage() =>
          apiClient.getEvents(
            finished: onlyFinished,
            bookmarked: selectedTab == HomeTab.bookmark,
            cursor: pageKey,
            size: size,
            field: sortingType.field,
            searchKeyword: query.isEmpty ? null : query,
            hostId: hostId,
            types: types,
            recruitingOnly: filter.onlyRecruiting,
            eventDateFrom: filter.eventDateFrom,
            eventDateTo: filter.eventDateTo,
            recruitmentDateFrom: filter.effectiveRecruitmentFrom,
            recruitmentDateTo: filter.effectiveRecruitmentTo,
          );
      var reqResult = await requestPage();
      if (!_isCurrentRequest(uid, revision)) return;
      if (!onlyFinished &&
          filter.includeFinished &&
          reqResult is RequestSuccess<EventsResponse> &&
          reqResult.data.events.isEmpty &&
          !reqResult.data.pageInfo.hasNext) {
        // Resolve finished matches before the paged view declares no results.
        onlyFinished = true;
        pageKey = null;
        reqResult = await requestPage();
      }
      // A host/filter change can happen while the previous request is pending.
      if (!_isCurrentRequest(uid, revision)) return;
      if (reqResult is RequestSuccess<EventsResponse>) {
        final response = reqResult.data;
        final guestFallback = reqResult.guestFallback;
        final pageInfo = response.pageInfo;
        final nextCursor = pageInfo.hasNext ? pageInfo.nextCursor : null;
        // The finished list can reuse active cursors. Within either list,
        // stop a cycle before appending a duplicate page or requesting more.
        final phaseKeys = currentKeys.skip(currentKeys.lastIndexOf(null) + 1);
        if (!response.hasUsableCursor ||
            (nextCursor != null && phaseKeys.contains(nextCursor))) {
          hasError = true;
          return;
        }
        // A temporary public response has no account-specific bookmarks.
        // Keep confirmed flags for matching cards, scoped to this account.
        final known = {
          if (guestFallback)
            for (final event
                in _cache.getEvents(uid)?.events ?? const <Event>[])
              event.id: event.isBookmarked,
        };
        final events = [
          for (final event in response.events)
            _bookmarkChanges.event(
              known.containsKey(event.id)
                  ? event.copyWith(isBookmarked: known[event.id]!)
                  : event,
            ),
        ];

        bool hasNext;
        if (filter.includeFinished) {
          if (onlyFinished) {
            hasNext = pageInfo.hasNext;
          } else {
            hasNext = true;
          }
        } else {
          hasNext = pageInfo.hasNext;
        }

        onlyFinishedMode = onlyFinished;
        pagingState = pagingState.copyWith(
          keys: [...currentKeys, nextCursor],
          pages: [
            ...currentPages,
            List<EventCard>.generate(
              events.length,
              (i) => EventCard(
                eventRx: Rx(events[i])..needsBookmarkRefresh = guestFallback,
              ),
            ),
          ],
          hasNextPage: hasNext,
        );

        if (!guestFallback &&
            defaultFeed &&
            searchQuery.isEmpty &&
            !sfService.hasFilterChanges() &&
            _selectedTab.value == HomeTab.event) {
          // The in-memory copy changes immediately. Slow disk I/O must not
          // keep the spinner up or block the next page behind the fetch lock.
          unawaited(_cache.saveEvents(uid, response.copyWith(events: events)));
        }
      } else {
        hasError = true;
        if (kDebugMode) {
          AppUtils.showSnackBar(
            '이벤트 목록을 불러오지 못했습니다: ${(reqResult as RequestFail).serverFail?.message ?? ""}',
          );
        }
      }
    } catch (ex, st) {
      hasError = true;
      if (kDebugMode) {
        print(ex.toString() + st.toString());
      }
      unawaited(reportError('Event page failed (${ex.runtimeType})', st));
    } finally {
      if (_isCurrentRequest(uid, revision)) {
        if (hasError) {
          if (preserveVisibleItems) {
            pagingState = previousPagingState.copyWith(
              error: previousPagingState.error,
            );
          } else {
            pagingState = pagingState.copyWith(
              keys: clearPage ? [] : Omit(),
              pages: clearPage ? [] : Omit(),
              error: true,
            );
          }
        }
        pagingState = pagingState.copyWith(isLoading: false);
      }
    }
  }

  Future<void> onBookmarkButtonClick(Rx<Event> eventRx) async {
    final authService = Get.find<AuthService>();
    if (!authService.isLoggined()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }

    if (!eventRx.canToggleBookmark()) return;
    final event = eventRx.value;
    if (!_bookmarkRequests.add(event.id)) return;

    try {
      analytics.logEvent(
        name: 'event_bookmark_button_click',
        parameters: {
          'event_id': event.id.toString(),
          'currentState': event.isBookmarked.toString(),
        },
      );
      eventRx.value = event.copyWith(isBookmarked: !event.isBookmarked);
      final saved = await toggleBookmark(event);
      if (saved == null) {
        eventRx.value = eventRx.value.copyWith(
          isBookmarked: event.isBookmarked,
        );
        return;
      }
      eventRx.value = eventRx.value.copyWith(isBookmarked: saved);
      BookmarkSync.event(event.id, saved);
    } catch (_) {
      eventRx.value = eventRx.value.copyWith(isBookmarked: event.isBookmarked);
      AppUtils.showSnackBar('북마크를 수정하지 못했어요. 다시 시도해 주세요.');
    } finally {
      _bookmarkRequests.remove(event.id);
    }
  }

  void applyEventBookmark(int eventId, bool isBookmarked) {
    _bookmarkChanges.add(eventId, isBookmarked);
    for (final card in pagingState.items ?? const <EventCard>[]) {
      final eventRx = card.eventRx;
      if (eventRx.value.id != eventId) continue;
      eventRx.value = eventRx.value.copyWith(isBookmarked: isBookmarked);
    }
    unawaited(
      _cache.applyBookmark(_auth.currentUser?.uid, eventId, isBookmarked),
    );
  }

  /// Null means the account's new bookmark state could not be confirmed.
  /// Rolling back the tapped icon must never publish an old value to other
  /// lists, the home widget, or another account's cache.
  Future<bool?> toggleBookmark(Event event) async {
    final uid = _auth.currentUser?.uid;
    final result = await Get.find<ApiClient>().toggleBookmark(event.id);
    if (isClosed || _auth.currentUser?.uid != uid) return null;
    if (result is RequestSuccess<bool> && !result.guestFallback) {
      final isBookmarked = result.data;
      if (isBookmarked) {
        _eventService.fire(EventBookmarkEvent());

        analytics.logAddToWishlist(
          items: [
            AnalyticsEventItem(
              itemId: event.id.toString(),
              itemName: event.title,
              itemBrand: event.host.name,
            ),
          ],
        );
      } else {
        analytics.logEvent(
          name: 'unbookmark',
          parameters: {'event_id': event.id.toString()},
        );
      }
      return isBookmarked;
    }
    final message = result is RequestFail ? result.serverFail?.message : null;
    AppUtils.showSnackBar(message ?? '북마크를 수정하지 못했습니다.');
    return null;
  }

  Future<void> openNotificationsPage() async {
    await Get.toNamed(Routes.NOTIFICATIONS);
    checkNewNotification();
  }
}
