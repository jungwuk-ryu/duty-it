import 'dart:async';
import 'dart:math';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

enum NotificationTab { all, event, volunteer, job }

class NotificationsViewController extends GetxController {
  ApiClient get _apiClient => Get.find<ApiClient>();
  bool _didMarkAllAsRead = false;
  bool _isMarkingAllAsRead = false;
  int _listGeneration = 0;
  int _subscriptionsGeneration = 0;
  static const int _pageSize = 20;
  // Alarms are paged by offset. Deleting a loaded alarm moves every later
  // alarm up by one, so the next request starts that much earlier.
  int _lastServerPage = -1;
  int _deletedSinceFetch = 0;

  final Rx<NotificationTab> selectedTab = NotificationTab.all.obs;
  final RxList<NotificationSubscription> subscriptions =
      <NotificationSubscription>[].obs;

  /// Whether [subscriptions] have been read: until then, an empty list does
  /// not mean that there are none.
  final RxBool _knowsSubscriptions = false.obs;

  final Rx<PagingState<int, AppNotification>> _pagingState =
      PagingState<int, AppNotification>().obs;
  PagingState<int, AppNotification> get pagingState => _pagingState.value;
  set pagingState(PagingState<int, AppNotification> state) =>
      _pagingState.value = state;

  @override
  void onInit() {
    super.onInit();

    // A digest push opens the list on the tab it is about.
    final arguments = Get.arguments;
    if (arguments is Map && arguments['tab'] is NotificationTab) {
      selectedTab.value = arguments['tab'] as NotificationTab;
    }
    fetchNotificationList();
    fetchSubscriptions();
  }

  Iterable<AppNotification> _visibleItems(List<List<AppNotification>>? pages) {
    final items = (pages ?? const <List<AppNotification>>[]).expand((p) => p);
    return switch (selectedTab.value) {
      NotificationTab.all => items,
      NotificationTab.event => items.where(_isEventNotification),
      NotificationTab.volunteer => items.where(_isVolunteerNotification),
      NotificationTab.job => items.where(_isJobNotification),
    };
  }

  List<AppNotification> get filteredNotifications =>
      _visibleItems(pagingState.pages).toList(growable: false);

  bool get isInitialLoading =>
      pagingState.isLoading && (pagingState.pages?.isEmpty ?? true);

  bool get isLoadingMore =>
      pagingState.isLoading && (pagingState.pages?.isNotEmpty ?? false);

  Object? get pageError => pagingState.error;

  bool get hasEventCondition =>
      subscriptions.any((subscription) => subscription.type.isEvent);

  bool get hasJobCondition =>
      subscriptions.any((subscription) => subscription.type.isJob);

  bool get hasVolunteerCondition =>
      subscriptions.any((subscription) => subscription.type.isVolunteer);

  String? get conditionMessage {
    if (!_knowsSubscriptions.value) return null;
    return switch (selectedTab.value) {
      NotificationTab.event when !hasEventCondition => '행사공고 맞춤 알림 조건이 없어요',
      NotificationTab.volunteer when !hasVolunteerCondition =>
        '봉사 맞춤 알림 조건이 없어요',
      NotificationTab.job when !hasJobCondition => '채용공고 맞춤 알림 조건이 없어요',
      _ => null,
    };
  }

  bool get hasNextPage => pagingState.hasNextPage;

  void selectTab(NotificationTab tab) {
    selectedTab.value = tab;
    if (tab != NotificationTab.all &&
        _visibleItems(pagingState.pages).isEmpty) {
      fetchNotificationList();
    }
  }

  Future<void> refreshNotificationList() async {
    await Future.wait([_fetchPages(refresh: true), fetchSubscriptions()]);
  }

  Future<void> fetchNotificationList() => _fetchPages();

  Future<void> retryNotificationList() =>
      pageError == null ? Future.value() : _fetchPages(retry: true);

  Future<void> _fetchPages({bool refresh = false, bool retry = false}) async {
    if (isClosed) return;
    if (!refresh &&
        (pagingState.isLoading ||
            !hasNextPage ||
            (pageError != null && !retry))) {
      return;
    }

    final generation = ++_listGeneration;
    if (refresh) {
      _lastServerPage = -1;
      _deletedSinceFetch = 0;
      // It may bring alarms that came since.
      _didMarkAllAsRead = false;
    }
    pagingState = refresh
        ? PagingState<int, AppNotification>(isLoading: true)
        : pagingState.copyWith(isLoading: true, error: null);

    while (true) {
      final deleted = _deletedSinceFetch;
      final nextKey = max(
        0,
        ((_lastServerPage + 1) * _pageSize - deleted) ~/ _pageSize,
      );
      final RequestResult<List<AppNotification>> result;
      try {
        result = await _apiClient.getNotificationList(nextKey, size: _pageSize);
      } catch (error) {
        if (!isClosed && generation == _listGeneration) {
          pagingState = pagingState.copyWith(isLoading: false, error: error);
        }
        return;
      }
      if (isClosed || generation != _listGeneration) return;

      if (result is RequestFail) {
        pagingState = pagingState.copyWith(isLoading: false, error: result);
        return;
      }

      final items = (result as RequestSuccess<List<AppNotification>>).data;
      _lastServerPage = nextKey;
      // Deletions made while this request was pending are still unaccounted.
      _deletedSinceFetch -= deleted;
      // A shifted page repeats alarms that are already shown.
      final shown = {
        for (final item in pagingState.items ?? const <AppNotification>[])
          item.id,
      };
      final fresh = [
        for (final item in items)
          if (shown.add(item.id)) item,
      ];
      final pages = [...?pagingState.pages, fresh];
      final hasNext = items.isNotEmpty;
      final needsMore =
          hasNext &&
          (fresh.isEmpty ||
              (selectedTab.value != NotificationTab.all &&
                  _visibleItems(pages).isEmpty));
      pagingState = pagingState.copyWith(
        isLoading: needsMore,
        pages: pages,
        keys: [...?pagingState.keys, nextKey],
        hasNextPage: hasNext,
      );
      unawaited(_markAllAsReadOnce());
      if (!needsMore) return;
    }
  }

  Future<void> fetchSubscriptions() async {
    if (isClosed) return;
    final generation = ++_subscriptionsGeneration;
    final result = await _apiClient.getSubscriptions();
    if (!isClosed &&
        generation == _subscriptionsGeneration &&
        result is RequestSuccess<List<NotificationSubscription>>) {
      subscriptions.assignAll(result.data);
      _knowsSubscriptions.value = true;
    }
  }

  Future<void> openNotificationSettings() async {
    await Get.toNamed(Routes.NOTIFICATION_SETTINGS);
    await fetchSubscriptions();
  }

  Future<void> openSelectedConditionSettings() async {
    final mode = switch (selectedTab.value) {
      NotificationTab.event => NotificationFilterMode.event,
      NotificationTab.volunteer => NotificationFilterMode.volunteer,
      NotificationTab.job => NotificationFilterMode.job,
      NotificationTab.all => null,
    };

    if (mode == null) {
      await openNotificationSettings();
      return;
    }

    await Get.toNamed(Routes.NOTIFICATION_FILTER, arguments: mode);
    // Whatever the page says of it: a save that failed halfway, or was left,
    // has saved some of the conditions.
    await fetchSubscriptions();
  }

  Future<void> _markAllAsReadOnce() async {
    if (_didMarkAllAsRead || _isMarkingAllAsRead) return;
    _isMarkingAllAsRead = true;
    try {
      final result = await _apiClient.readAllNotification();
      _didMarkAllAsRead = result is RequestSuccess<bool> && result.data;
    } finally {
      _isMarkingAllAsRead = false;
    }
  }

  Future<bool> deleteNotification(int id) async {
    RequestResult rst = await _apiClient.deleteNotification(id);
    bool success =
        !(rst is RequestFail || (rst is RequestSuccess && rst.data == false));
    if (isClosed) return false;
    if (!success) {
      AppUtils.showSnackBar('알림을 삭제하지 못했어요. 다시 시도해 주세요.');
      return false;
    }

    final currentPages = pagingState.pages ?? <List<AppNotification>>[];
    final currentKeys = pagingState.keys ?? <int>[];
    if (currentPages.any((page) => page.any((n) => n.id == id))) {
      _deletedSinceFetch++;
    }

    final List<List<AppNotification>> updatedPages = [];
    final List<int> updatedKeys = [];

    for (int i = 0; i < currentPages.length; i++) {
      final List<AppNotification> page = currentPages[i]
          .where((n) => n.id != id)
          .toList();

      if (page.isNotEmpty) {
        updatedPages.add(page);
        updatedKeys.add(currentKeys[i]);
      }
    }

    pagingState = pagingState.copyWith(pages: updatedPages, keys: updatedKeys);

    return success;
  }

  bool _isEventNotification(AppNotification notification) {
    return notification.event != null ||
        notification.type.startsWith('EVENT_') ||
        notification.type.startsWith('RECRUITMENT_');
  }

  bool _isVolunteerNotification(AppNotification notification) {
    return notification.volunteerProgram != null ||
        notification.type.startsWith('VOLUNTEER_');
  }

  bool _isJobNotification(AppNotification notification) {
    return notification.jobPosting != null ||
        notification.type.startsWith('JOB_');
  }
}
