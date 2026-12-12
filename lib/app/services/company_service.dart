import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// A company whose bookmark the user changed, for the screens that list it.
typedef CompanyBookmarkChange = ({Company company, bool isBookmarked});

/// Company bookmarks and new-posting alerts, kept in one place so that a
/// change made on one screen shows on every screen with the same company.
///
/// Both are per account: what a guest saw is dropped when someone signs in.
class CompanyService extends GetxService {
  CompanyService({
    ApiClient Function()? api,
    String? Function()? currentUid,
    bool Function()? pushTurnedOff,
    void Function()? openLogin,
    void Function(String message, {Widget? mainButton})? showMessage,
    Future<PermissionStatus> Function()? requestPermission,
    void Function(String name, Map<String, Object> parameters)? log,
  }) : _api = api ?? Get.find<ApiClient>,
       _currentUid =
           currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
       _pushTurnedOff = pushTurnedOff ?? _appPushTurnedOff,
       _openLogin = openLogin ?? (() => Get.toNamed(Routes.LOGIN)),
       _showMessage = showMessage ?? AppUtils.showSnackBar,
       _requestPermission =
           requestPermission ?? (() => Permission.notification.request()),
       _log = log ?? _logAnalytics;

  final ApiClient Function() _api;
  final String? Function() _currentUid;
  final bool Function() _pushTurnedOff;
  final void Function() _openLogin;
  final void Function(String, {Widget? mainButton}) _showMessage;
  final Future<PermissionStatus> Function() _requestPermission;
  final void Function(String, Map<String, Object>) _log;

  static CompanyService ensureRegistered() => Get.isRegistered<CompanyService>()
      ? Get.find<CompanyService>()
      : Get.put(CompanyService(), permanent: true);

  /// Job alerts were changed on another screen, such as the alert settings:
  /// the company screens catch up with the server.
  static void alertsChanged() {
    if (!Get.isRegistered<CompanyService>()) return;
    unawaited(Get.find<CompanyService>().loadAlerts(force: true));
  }

  String? _owner;
  final _bookmarks = <int, bool>{}.obs;
  final _alerts = <int, int>{}.obs;
  final _busyBookmarks = <int>{}.obs;
  final _busyAlerts = <int>{}.obs;
  final _changes = StreamController<CompanyBookmarkChange>.broadcast();
  final RxBool alertsLoaded = false.obs;
  Future<void>? _loadingAlerts;
  int _alertRequest = 0;

  // Changes made here, in order, so an answer the server gave before one of
  // them cannot undo it.
  int _sequence = 0;
  final _bookmarkChangedAt = <int, int>{};
  final _alertChangedAt = <int, int>{};

  /// Taken before asking the server about companies, and handed to
  /// [remember] with its answer.
  int get mark => _sequence;

  /// Whether the company's bookmark changed here after [mark] was taken.
  bool bookmarkChangedSince(int companyId, int mark) =>
      (_bookmarkChangedAt[companyId] ?? -1) > mark;

  /// Bookmarks confirmed by the server, newest change last.
  Stream<CompanyBookmarkChange> get changes => _changes.stream;

  /// Read in builds, so it only reads: a cache left by another account is
  /// ignored here and dropped by the next change.
  bool isBookmarked(Company company) {
    final cached = _bookmarks[company.id];
    return _owner == _currentUid()
        ? cached ?? company.isBookmarked
        : company.isBookmarked;
  }

  bool hasAlert(int companyId) {
    final has = _alerts.containsKey(companyId);
    return _owner == _currentUid() && has;
  }

  bool isBookmarkBusy(int companyId) => _busyBookmarks.contains(companyId);
  bool isAlertBusy(int companyId) => _busyAlerts.contains(companyId);

  /// Takes what the server said of [companies] as the latest, except for a
  /// bookmark changing right now or changed here since [since], the [mark]
  /// taken when the server was asked.
  void remember(Iterable<Company> companies, {required int since}) {
    _syncOwner();
    for (final company in companies) {
      final id = company.id;
      if (_busyBookmarks.contains(id) || bookmarkChangedSince(id, since)) {
        continue;
      }
      if (_bookmarks[id] != company.isBookmarked) {
        _bookmarks[id] = company.isBookmarked;
      }
    }
  }

  /// Loads which companies the user gets new-posting alerts for: once per
  /// account, or again when [force]d, in place of a load under way.
  Future<void> loadAlerts({bool force = false}) {
    _syncOwner();
    if (_owner == null) return Future.value();
    if (!force) {
      if (alertsLoaded.value) return Future.value();
      if (_loadingAlerts case final loading?) return loading;
    }
    late final Future<void> loading;
    loading = _fetchAlerts(++_alertRequest).whenComplete(() {
      if (identical(_loadingAlerts, loading)) _loadingAlerts = null;
    });
    return _loadingAlerts = loading;
  }

  Future<void> _fetchAlerts(int request) async {
    final owner = _owner;
    final since = _sequence;
    RequestResult<List<NotificationSubscription>> result;
    try {
      result = await _api().getSubscriptions(
        type: NotificationSubscriptionType.jobCompany,
      );
    } catch (_) {
      // Left as it was, to be asked again by the next screen that needs it.
      return;
    }
    if (owner != _currentUid() || request != _alertRequest) return;
    if (result is! RequestSuccess<List<NotificationSubscription>>) return;
    final loaded = {
      for (final subscription in result.data)
        if (subscription.company case final company?
            when subscription.type == NotificationSubscriptionType.jobCompany)
          company.id: subscription.id,
    };
    // An alert turned on or off here meanwhile is newer than the answer.
    for (final MapEntry(key: id, value: at) in _alertChangedAt.entries) {
      if (at <= since) continue;
      if (_alerts[id] case final subscriptionId?) {
        loaded[id] = subscriptionId;
      } else {
        loaded.remove(id);
      }
    }
    _alerts.assignAll(loaded);
    alertsLoaded.value = true;
  }

  /// Bookmarks [company], or removes its bookmark. A guest is sent to sign
  /// in first. A new bookmark offers the company's alerts unless the screen
  /// shows that switch itself, and a removed one can be undone. Returns the
  /// bookmark as it now stands, or null if nothing changed.
  Future<bool?> toggleBookmark(
    Company company, {
    bool offerAlert = true,
  }) async {
    _syncOwner();
    if (_owner == null) {
      _openLogin();
      return null;
    }
    final id = company.id;
    if (!_busyBookmarks.add(id)) return null;
    final owner = _owner;
    final before = isBookmarked(company);
    _bookmarks[id] = !before;
    _bookmarkChangedAt[id] = ++_sequence;
    unawaited(HapticFeedback.lightImpact());
    try {
      final result = await _api().toggleCompanyBookmark(id);
      if (owner != _currentUid()) return null;
      _bookmarkChangedAt[id] = ++_sequence;
      if (result is RequestSuccess<bool>) {
        final now = result.data;
        _bookmarks[id] = now;
        _changes.add((company: company, isBookmarked: now));
        _log(now ? 'company_bookmark' : 'company_unbookmark', {
          'company_id': id,
        });
        if (now && offerAlert) {
          await loadAlerts();
          if (owner == _currentUid() && !_alerts.containsKey(id)) {
            _offerAlert(company);
          }
        } else if (!now) {
          _offerUndo(company);
        }
        return now;
      }
      _bookmarks[id] = before;
      _showMessage(
        (result as RequestFail).serverFail?.message ?? '북마크를 바꾸지 못했어요.',
      );
      return null;
    } finally {
      _busyBookmarks.remove(id);
    }
  }

  /// Turns the alert for [company]'s new postings on or off. Returns whether
  /// it is on now, or null if nothing changed.
  Future<bool?> toggleAlert(Company company) async {
    _syncOwner();
    if (_owner == null) {
      _openLogin();
      return null;
    }
    final id = company.id;
    if (!_busyAlerts.add(id)) return null;
    final owner = _owner;
    try {
      await loadAlerts();
      if (owner != _currentUid()) return null;
      final subscriptionId = _alerts[id];
      if (subscriptionId != null) {
        final result = await _api().deleteSubscription(subscriptionId);
        if (owner != _currentUid()) return null;
        if (result is RequestSuccess<bool> && result.data) {
          _alerts.remove(id);
          _alertChangedAt[id] = ++_sequence;
          unawaited(HapticFeedback.lightImpact());
          _showMessage('${_name(company)} 새 공고 알림을 껐어요.');
          _log('company_alert_off', {'company_id': id});
          return false;
        }
        // Turned off elsewhere, perhaps, such as in the alert settings.
        await loadAlerts(force: true);
        if (owner != _currentUid()) return null;
        if (!_alerts.containsKey(id)) {
          _showMessage('${_name(company)} 새 공고 알림은 이미 꺼져 있어요.');
          return false;
        }
        _showMessage('알림을 끄지 못했어요. 다시 시도해 주세요.');
        return null;
      }

      final result = await _api().createSubscription(
        NotificationSubscriptionDraft(
          type: NotificationSubscriptionType.jobCompany,
          company: NotificationCompany.of(company),
        ),
      );
      if (owner != _currentUid()) return null;
      if (result is! RequestSuccess<NotificationSubscription>) {
        // Turned on elsewhere, perhaps: show what the server has.
        await loadAlerts(force: true);
        if (_alerts.containsKey(id)) return true;
        _showMessage(
          (result as RequestFail).serverFail?.message ??
              '알림을 켜지 못했어요. 다시 시도해 주세요.',
        );
        return null;
      }
      _alerts[id] = result.data.id;
      _alertChangedAt[id] = ++_sequence;
      unawaited(HapticFeedback.mediumImpact());
      _log('company_alert_on', {'company_id': id});
      await _confirmAlertCanReach(company);
      return true;
    } finally {
      _busyAlerts.remove(id);
    }
  }

  /// A new bookmark is a good moment to offer the company's alerts.
  void _offerAlert(Company company) {
    if (_alerts.containsKey(company.id)) return;
    _showMessage(
      '북마크했어요. 새 공고 알림도 받아 볼까요?',
      mainButton: _SnackAction(
        label: '알림 받기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          unawaited(toggleAlert(company));
        },
      ),
    );
  }

  void _offerUndo(Company company) {
    _showMessage(
      '북마크를 해제했어요.',
      mainButton: _SnackAction(
        label: '되돌리기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          unawaited(toggleBookmark(company, offerAlert: false));
        },
      ),
    );
  }

  /// An alert only reaches the user with notifications allowed on the
  /// device and push turned on in the app's settings.
  Future<void> _confirmAlertCanReach(Company company) async {
    PermissionStatus permission;
    try {
      permission = await _requestPermission();
    } catch (_) {
      permission = PermissionStatus.denied;
    }
    if (!permission.isGranted && !permission.isProvisional) {
      _showMessage('알림을 켰어요. 기기 설정에서 듀잇 알림을 허용해 주세요.');
      return;
    }
    if (_pushTurnedOff()) {
      _showMessage(
        '알림을 켰어요. 앱 설정에서 푸시 알림도 켜 주세요.',
        mainButton: _SnackAction(
          label: '설정',
          onTap: () {
            if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
            Get.toNamed(Routes.NOTIFICATION_SETTINGS);
          },
        ),
      );
      return;
    }
    _showMessage('${_name(company)}에 새 공고가 올라오면 알려드릴게요.');
  }

  /// Drops what belongs to an account that is no longer signed in.
  void _syncOwner() {
    final uid = _currentUid();
    if (uid == _owner) return;
    _owner = uid;
    _bookmarks.clear();
    _alerts.clear();
    _bookmarkChangedAt.clear();
    _alertChangedAt.clear();
    alertsLoaded.value = false;
    _loadingAlerts = null;
    _alertRequest++;
  }

  static String _name(Company company) =>
      company.name.isEmpty ? '이 회사' : company.name;

  static bool _appPushTurnedOff() {
    if (!Get.isRegistered<AuthService>()) return false;
    return Get.find<AuthService>().appUser?.alarmSettings.push == false;
  }

  static void _logAnalytics(String name, Map<String, Object> parameters) {
    unawaited(
      FirebaseAnalytics.instance
          .logEvent(name: name, parameters: parameters)
          .catchError((_) {}),
    );
  }

  @override
  void onClose() {
    _changes.close();
    super.onClose();
  }
}

class _SnackAction extends StatelessWidget {
  const _SnackAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      // The snack bar is dark in either theme.
      foregroundColor: AppPalette.dark.accent,
      // A button's own style replaces the theme's font.
      textStyle: const TextStyle(
        fontFamily: FontFamily.pretendard,
        fontSize: 15,
        fontWeight: FontWeight.w800,
      ),
    ),
    child: Text(label),
  );
}
