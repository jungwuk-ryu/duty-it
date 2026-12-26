import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_organization_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:synchronized/synchronized.dart';

class NotificationSettingsController extends GetxController {
  final Lock _settingUpdateLock = Lock();
  final RxBool hasPermission = false.obs;
  final RxBool isLoading = false.obs;
  final RxList<NotificationSubscription> subscriptions =
      <NotificationSubscription>[].obs;
  (String?, int?)? _subscriptionsOwner;
  int _readRevision = 0;
  int _permissionRevision = 0;
  bool _removing = false;

  ApiClient get api => Get.find<ApiClient>();
  AuthService get authService => Get.find<AuthService>();

  (String?, int?) get _account =>
      (authService.profileUid, authService.appUser?.id);

  bool _current((String?, int?) account) =>
      !isClosed &&
      authService.profileUid == account.$1 &&
      (account.$2 == null || authService.appUser?.id == account.$2);

  AlarmSettings? get settings => authService.appUser?.alarmSettings;

  bool get pushNoti => hasPermission.value ? (settings?.push ?? false) : false;

  /// Alarms for bookmarked events and volunteer programs, which the server
  /// sends under one switch.
  bool get bookmarkNoti => settings?.bookmark ?? false;

  bool get calendarNoti => settings?.calendar ?? false;

  bool get marketingNoti => settings?.marketing ?? false;

  bool get eventCustomNoti =>
      subscriptions.any((subscription) => subscription.type.isEvent);

  bool get jobCustomNoti =>
      subscriptions.any((subscription) => subscription.type.isJob);

  bool get volunteerCustomNoti =>
      subscriptions.any((subscription) => subscription.type.isVolunteer);

  int get eventCustomCount =>
      subscriptions.where((subscription) => subscription.type.isEvent).length;

  int get jobCustomCount =>
      subscriptions.where((subscription) => subscription.type.isJob).length;

  int get volunteerCustomCount => subscriptions
      .where((subscription) => subscription.type.isVolunteer)
      .length;

  /// Alarms may be allowed or turned off in the phone's settings meanwhile.
  AppLifecycleListener? _backToApp;

  @override
  void onInit() {
    super.onInit();
    _backToApp = AppLifecycleListener(onResume: _updatePermissionStatus);
    refreshSettings();
  }

  @override
  void onClose() {
    _backToApp?.dispose();
    super.onClose();
  }

  Future<void> refreshSettings() async {
    if (isClosed || _removing) return;
    final account = _account;
    if (_subscriptionsOwner != account) subscriptions.clear();
    isLoading.value = true;
    try {
      // A permission plugin upgrade must not hide the server's subscriptions.
      unawaited(_updatePermissionStatus());
      if (!authService.isLoggined()) {
        subscriptions.clear();
        return;
      }

      final user = await _ensureAppUserLoaded();
      if (user == null || !_current(account)) return;

      await _fetchSubscriptions();
    } finally {
      if (!isClosed) isLoading.value = false;
    }
  }

  Future<void> togglePushNoti() async {
    HapticFeedback.mediumImpact();

    if (!hasPermission.value) {
      final account = _account;
      try {
        final status = await Permission.notification.request();
        if (!_current(account)) return;
        await _updatePermissionStatus();
        if (!_current(account)) return;
        if (status.isPermanentlyDenied || status.isRestricted) {
          await openAppSettings();
          return;
        }
      } catch (_) {
        if (_current(account)) AppUtils.showSnackBar('기기의 알림 권한을 확인하지 못했어요.');
        return;
      }

      if (settings?.push ?? true) return;
    }

    if (!hasPermission.value) return;

    await _updateAlarmSettings(
      (user) => user.alarmSettings.copyWith(push: !user.alarmSettings.push),
    );
  }

  Future<void> toggleBookmarkNoti() async {
    HapticFeedback.mediumImpact();

    await _updateAlarmSettings(
      (user) =>
          user.alarmSettings.copyWith(bookmark: !user.alarmSettings.bookmark),
    );
  }

  Future<void> toggleCalendarNoti() async {
    HapticFeedback.mediumImpact();

    await _updateAlarmSettings(
      (user) =>
          user.alarmSettings.copyWith(calendar: !user.alarmSettings.calendar),
    );
  }

  Future<void> toggleMarketingNoti() async {
    HapticFeedback.mediumImpact();

    await _updateAlarmSettings(
      (user) =>
          user.alarmSettings.copyWith(marketing: !user.alarmSettings.marketing),
    );
  }

  Future<void> toggleEventCustomNoti() async {
    if (eventCustomNoti) {
      await _deleteSubscriptions((subscription) => subscription.type.isEvent);
      return;
    }

    await openCustomFilter(NotificationFilterMode.event);
  }

  Future<void> toggleJobCustomNoti() async {
    if (jobCustomNoti) {
      await _deleteSubscriptions((subscription) => subscription.type.isJob);
      // Company alerts went with them.
      CompanyService.alertsChanged();
      return;
    }

    await openCustomFilter(NotificationFilterMode.job);
  }

  Future<void> toggleVolunteerCustomNoti() async {
    if (volunteerCustomNoti) {
      await _deleteSubscriptions(
        (subscription) => subscription.type.isVolunteer,
      );
      // Organization alerts went with them.
      VolunteerOrganizationController.alertsChanged();
      return;
    }

    await openCustomFilter(NotificationFilterMode.volunteer);
  }

  Future<void> openCustomFilter(NotificationFilterMode mode) async {
    await Get.toNamed(Routes.NOTIFICATION_FILTER, arguments: mode);
    // Whatever the page says of it: a save that failed halfway, or was left,
    // has saved some of the conditions.
    await refreshSettings();
  }

  Future<void> _deleteSubscriptions(
    bool Function(NotificationSubscription subscription) predicate,
  ) async {
    if (isClosed || _removing) return;
    final account = _subscriptionsOwner ?? _account;
    if (!_current(account)) {
      await refreshSettings();
      return;
    }
    HapticFeedback.mediumImpact();

    final targets = subscriptions.where(predicate).toList();
    _removing = true;
    _readRevision++;
    try {
      for (final subscription in targets) {
        if (!_current(account)) return;
        final result = await api.deleteSubscription(subscription.id);
        if (!_current(account)) return;
        if (result is! RequestSuccess<bool> || !result.data) {
          AppUtils.showSnackBar(
            (result is RequestFail ? result.serverFail?.message : null) ??
                '맞춤 알림 설정을 변경하지 못했어요.',
          );
          break;
        }
        // A later removal or the follow-up read can fail. Keep the ids
        // already removed out of the retry.
        subscriptions.removeWhere((s) => s.id == subscription.id);
      }
      if (_current(account)) await _fetchSubscriptions();
    } finally {
      _removing = false;
      if (!isClosed && !_current(account)) subscriptions.clear();
    }
  }

  Future<void> _fetchSubscriptions() async {
    final revision = ++_readRevision;
    final owner = _account;
    final result = await api.getSubscriptions();
    if (revision != _readRevision || !_current(owner)) return;
    if (result is RequestFail) {
      AppUtils.showSnackBar(
        result.serverFail?.message ?? '맞춤 알림 설정을 불러오지 못했어요.',
      );
      return;
    }

    _subscriptionsOwner = owner;
    subscriptions.assignAll(
      (result as RequestSuccess<List<NotificationSubscription>>).data,
    );
  }

  Future<void> _updateAlarmSettings(
    AlarmSettings Function(AppUser user) update,
  ) async {
    final account = _account;
    await _settingUpdateLock.synchronized(() async {
      if (!_current(account)) return;
      final user = await _ensureAppUserLoaded();
      if (user == null || !_current(account)) return;

      final result = await api.updateUserSettings(update(user));

      if (_current(account) && result is RequestFail) {
        AppUtils.showSnackBar(
          result.serverFail?.message ?? '알림 설정을 변경하지 못했어요.',
        );
      }
    });
  }

  Future<void> _updatePermissionStatus() async {
    final revision = ++_permissionRevision;
    try {
      final status = await Permission.notification.status.timeout(
        const Duration(seconds: 3),
      );
      if (isClosed || revision != _permissionRevision) return;
      hasPermission.value = status.isGranted || status.isProvisional;
    } catch (_) {
      if (!isClosed && revision == _permissionRevision) {
        hasPermission.value = false;
      }
    }
  }

  Future<AppUser?> _ensureAppUserLoaded() async {
    final user = await authService.ensureAppUserLoaded();
    if (user == null) {
      AppUtils.showSnackBar('사용자 정보를 불러오지 못했어요. 다시 시도해 주세요.');
    }
    return user;
  }
}
