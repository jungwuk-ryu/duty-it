import 'dart:async';
import 'dart:developer';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/services/auth/models/social_login_result.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:duty_it/app/services/auth/strategies/apple_login_strategy.dart';
import 'package:duty_it/app/services/auth/strategies/google_login_strategy.dart';
import 'package:duty_it/app/services/auth/strategies/social_login_strategy.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/push_token_service.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

enum SocialProvider {
  kakao('카카오'),
  google('Google'),
  apple('Apple');

  final String displayName;

  const SocialProvider(this.displayName);

  static SocialProvider? getByName(String? name) {
    for (var provider in SocialProvider.values) {
      if (provider.name == name) return provider;
    }

    return null;
  }
}

class AuthService extends GetxService {
  static const String storageBoxName = "authService";
  static const String _appUserKey = 'app_user';
  static const String _lastUsedProviderKey = 'last_used_provider';
  static const String _listsDevicesKey = 'server_lists_devices';
  static const _logoutTimeout = Duration(seconds: 15);

  AuthService({
    this._currentUserLoader,
    this._firebaseAuth,
    LocalBox Function(String boxName)? storageFactory,
    Future<void> Function(String? userId)? analyticsUserIdSetter,
  }) : _storageFactory = storageFactory ?? LocalBox.new,
       _analyticsUserIdSetter = analyticsUserIdSetter ?? _setAnalyticsUserId;

  final Map<SocialProvider, SocialLoginStrategy> _strategies = {};
  final Rxn<AppUser> _appUser = Rxn();
  late final LocalBox _box = _storageFactory(storageBoxName);
  Future<AppUser?>? _appUserLoadFuture;
  final Future<RequestResult<AppUser>> Function()? _currentUserLoader;
  final FirebaseAuth? _firebaseAuth;
  FirebaseAuth get _auth => _firebaseAuth ?? FirebaseAuth.instance;
  StreamSubscription<User?>? _authSubscription;
  String? _profileUid;
  final LocalBox Function(String boxName) _storageFactory;
  final Future<void> Function(String? userId) _analyticsUserIdSetter;
  Future<void> _analyticsUpdate = Future.value();
  Future<void> _analyticsWait = Future.value();
  String? _analyticsUserId;
  bool _analyticsIdentityInitialized = false;
  int _userRevision = 0;

  /// The account the screen belongs to, even while its profile loads.
  String? get profileUid => _profileUid;

  bool _isCurrent(String? uid) =>
      !isClosed && _profileUid == uid && _auth.currentUser?.uid == uid;

  AppUser? get appUser {
    final profile = _appUser.value;
    return profile != null && !isClosed && _profileUid == _auth.currentUser?.uid
        ? profile
        : null;
  }

  set appUser(AppUser? user) {
    if (isClosed) return;
    final uid = _auth.currentUser?.uid;
    _selectProfile(uid);
    _userRevision++;
    _appUser.value = uid == null ? null : user;

    if (user != null && uid != null) {
      _box.write(_appUserKey, {'uid': uid, 'profile': user.toJson()});
    } else {
      _box.remove(_appUserKey);
    }
    unawaited(syncAnalyticsUserId());
  }

  static Future<void> _setAnalyticsUserId(String? userId) {
    return FirebaseAnalytics.instance.setUserId(id: userId);
  }

  Future<void> syncAnalyticsUserId() {
    // Match the web's backend member ID, rather than email or Firebase UID.
    final uid = _auth.currentUser?.uid;
    final userId = appUser?.id.toString();
    if (_analyticsIdentityInitialized && userId == _analyticsUserId) {
      return _analyticsWait;
    }
    _analyticsIdentityInitialized = true;
    _analyticsUserId = userId;
    // Serialize native SDK calls so a slow previous account cannot win later.
    _analyticsUpdate = _analyticsUpdate.then((_) async {
      try {
        if (isClosed || (userId != null && _auth.currentUser?.uid != uid)) {
          return;
        }
        await _analyticsUserIdSetter(userId);
      } catch (e, st) {
        if (_analyticsUserId == userId) _analyticsIdentityInitialized = false;
        log('Failed to update Analytics user ID', error: e, stackTrace: st);
      }
    });
    // A missing plugin reply must not block startup, login or logout. Bound
    // only the caller's wait so a late write cannot overtake the next one.
    return _analyticsWait = _analyticsUpdate.timeout(
      const Duration(seconds: 2),
      onTimeout: () {},
    );
  }

  SocialLoginStrategy? _currentStrategy;

  @override
  void onInit() {
    super.onInit();
    _initStrategies();

    // GetX retries onInit on this instance if the auth plugin threw before
    // the listener was installed. The signed-in account may have changed.
    _appUser.value = null;
    _profileUid = _auth.currentUser?.uid;
    _loadCachedAppUser(_profileUid);
    unawaited(syncAnalyticsUserId());
    _authSubscription = _auth.authStateChanges().listen((user) {
      // A delayed signal must not select a user who has already signed out.
      if (user?.uid == _auth.currentUser?.uid) _selectProfile(user?.uid);
    }, onError: _report);
  }

  @override
  void onClose() {
    _authSubscription?.cancel();
    super.onClose();
  }

  void _selectProfile(String? uid) {
    if (_profileUid == uid) return;
    _profileUid = uid;
    _userRevision++;
    _appUserLoadFuture = null;
    _appUser.value = null;
    if (uid == null) {
      _box.remove(_appUserKey);
    } else {
      _loadCachedAppUser(uid);
    }
    unawaited(syncAnalyticsUserId());
  }

  void _loadCachedAppUser(String? uid) {
    final cached = _box.read(_appUserKey);
    if (cached == null) return;
    if (cached is! Map ||
        cached['uid'] is! String ||
        cached['profile'] is! Map<String, dynamic>) {
      // Older versions stored a bare profile whose owner cannot be verified.
      _box.remove(_appUserKey);
      return;
    }
    if (uid == null) return;
    if (cached['uid'] != uid) {
      _box.remove(_appUserKey);
      return;
    }

    try {
      final profile = cached['profile'] as Map<String, dynamic>;
      // The generated decoder truncates fractions to an unrelated member ID.
      final id = profile['id'];
      if (id is! int || id <= 0) return;
      _appUser.value = AppUser.fromJson(profile);
    } catch (e, st) {
      if (kDebugMode) {
        log('Failed to load app user!', error: e, stackTrace: st);
      }
    }
  }

  void _initStrategies() {
    _strategies[SocialProvider.google] = GoogleLoginStrategy();
    _strategies[SocialProvider.apple] = AppleLoginStrategy();
  }

  SocialProvider getLastUsedProvider() {
    final stored = SocialProvider.getByName(
      _box.read<String>(_lastUsedProviderKey),
    );
    if (stored != null) return stored;
    // An iPhone keeps Firebase's account when the app is deleted, but not what
    // the app stored.
    final providers = _auth.currentUser?.providerData ?? const [];
    return providers.any((provider) => provider.providerId == 'apple.com')
        ? SocialProvider.apple
        : SocialProvider.google;
  }

  Future<SocialLoginResult> socialLogin(SocialProvider provider) async {
    SocialLoginStrategy? strategy = _strategies[provider];
    if (strategy == null) {
      return SocialLoginFail(reason: "지원하지 않는 소셜 로그인입니다.");
    }

    // A guest has no account to disconnect. A redundant native sign-out
    // can block first sign-in or erase a session restored during startup.
    if (isLoggined()) await logout();
    var result = await strategy.login();
    if (result is SocialLoginSuccess) {
      // Native sign-in can finish before its auth event is delivered.
      _selectProfile(_auth.currentUser?.uid);
      _currentStrategy = strategy;
      _box.write(_lastUsedProviderKey, provider.name);
    }

    return result;
  }

  Future<void> logout() async {
    final uid = _profileUid;
    if (!_isCurrent(uid)) throw StateError('Account changed before logout');
    await DutySyncService.current?.finish();
    await FriendService.current?.finish();
    await WakeHelp.current?.finish();
    await DiaryVault.current?.finish();
    if (!_isCurrent(uid)) throw StateError('Account changed during logout');
    await _unregisterDeviceSafely();
    if (!_isCurrent(uid)) throw StateError('Account changed during logout');
    await _signOutDeviceSafely();
    if (!_isCurrent(uid)) throw StateError('Account changed during logout');
    if (Get.isRegistered<ApiClient>()) {
      Get.find<ApiClient>().invalidateSession();
    }

    try {
      await _signOut(uid);
    } catch (_) {
      if (_isCurrent(uid)) _resumePushSync();
      rethrow;
    }

    if (!await _finishLogout()) {
      throw StateError('Account changed during logout');
    }
  }

  Future<bool> withdraw() async {
    final user = _auth.currentUser;
    final memberId = appUser?.id;
    if (user == null || memberId == null) {
      AppUtils.showSnackBar('회원탈퇴 중 알 수 없는 오류가 발생했어요.');
      return false;
    }

    // Removing a device can refresh the session. A Firebase UID can have
    // a new member ID after the previous membership was deleted elsewhere.
    bool stillConfirmed() {
      if (!_isCurrent(user.uid)) return false;
      if (appUser?.id == memberId) return true;
      _resumePushSync();
      AppUtils.showSnackBar('계정이 변경됐어요. 다시 확인해 주세요.');
      return false;
    }

    final api = Get.find<ApiClient>();
    await _unregisterDeviceSafely();
    if (!stillConfirmed()) return false;
    final RequestResult<void> reqResult;
    try {
      reqResult = await api.withdrawUser();
    } catch (_) {
      if (_isCurrent(user.uid)) _resumePushSync();
      rethrow;
    }
    if (!stillConfirmed()) return false;
    if (reqResult is RequestFail) {
      _resumePushSync();
      AppUtils.showSnackBar('회원탈퇴 중 오류가 발생했어요.');
      if (reqResult.serverFail != null) {
        AppUtils.showSnackBar(reqResult.serverFail!.message);
      }
      return false;
    }

    api.invalidateSession();
    await DutySyncService.current?.forgetAccount();
    DiaryVault.current?.forgetAccount();
    WakeHelp.current?.forgetAccount();
    await _deleteFirebaseUserSafely(user, memberId);
    if (stillConfirmed()) {
      // The server already removed this account. Do not offer to delete
      // the same cached profile again if the SDK also failed to sign out.
      appUser = null;
      AppUtils.showSnackBar('탈퇴했지만 기기에서 로그아웃하지 못했어요. 로그아웃을 다시 시도해 주세요.');
      return false;
    }
    return _finishLogout();
  }

  Future<AppUser?> ensureAppUserLoaded() {
    final uid = _auth.currentUser?.uid;
    _selectProfile(uid);
    AppUser? profileForCaller() =>
        _auth.currentUser?.uid == uid ? appUser : null;
    if (uid == null || appUser != null) {
      return syncAnalyticsUserId().then((_) => profileForCaller());
    }
    if (_appUserLoadFuture != null) return _appUserLoadFuture!;

    final revision = _userRevision;
    late final Future<AppUser?> future;
    future =
        (() async {
          try {
            final result = await _loadCurrentUser();
            if (isClosed) return null;
            _selectProfile(_auth.currentUser?.uid);
            if (_profileUid == uid &&
                revision == _userRevision &&
                result is RequestSuccess<AppUser>) {
              appUser = result.data;
            }
            await syncAnalyticsUserId();
          } catch (e, st) {
            _report(e, st);
          }
          return profileForCaller();
        })().whenComplete(() {
          if (identical(_appUserLoadFuture, future)) _appUserLoadFuture = null;
        });

    _appUserLoadFuture = future;
    return future;
  }

  Future<bool> _finishLogout() async {
    bool signedOut() => !isClosed && _auth.currentUser == null;
    if (!signedOut()) return false;
    final strategy = _currentStrategy;
    _currentStrategy = null;
    try {
      await strategy?.logout().timeout(_logoutTimeout);
    } catch (e, st) {
      _report(e, st);
    }
    if (!signedOut()) return false;
    appUser = null;
    _appUserLoadFuture = null;
    await syncAnalyticsUserId();

    // The home screen must not keep showing this account's bookmarks.
    if (!signedOut()) return false;
    await HomeWidgetService.current?.clear().catchError(_report);

    if (signedOut() && Get.isRegistered<CalendarViewController>()) {
      await Get.find<CalendarViewController>().clearCache().catchError(_report);
    }
    return signedOut();
  }

  void _resumePushSync() {
    if (Get.isRegistered<PushTokenService>()) {
      Get.find<PushTokenService>().resumeAfterFailedLogout();
    }
  }

  Future<void> _unregisterDeviceSafely() async {
    if (!isLoggined() || !Get.isRegistered<PushTokenService>()) return;

    try {
      if (!await Get.find<PushTokenService>().unregisterForLogout()) {
        _report('Failed to unregister device token', StackTrace.current);
      }
    } catch (e, st) {
      _report(e, st);
    }
  }

  /// Takes this phone off the account's list of devices.
  Future<void> _signOutDeviceSafely() async {
    if (!Get.isRegistered<ApiClient>()) return;
    final api = Get.find<ApiClient>();
    if (!api.isSignedInAsDevice) return;
    try {
      await api.signOutThisDevice().timeout(const Duration(seconds: 3));
    } catch (_) {
      // It stays on the list until another device takes it off.
    }
  }

  // Reporting must not interrupt recovery when the plugin is unavailable.
  static void _report(Object error, StackTrace stack) {
    Future.sync(() => FirebaseCrashlytics.instance.recordError(error, stack))
        .ignore();
  }

  Future<void> _signOut(String? uid) async {
    await _auth.signOut().timeout(_logoutTimeout);
    await _awaitFirebaseLogout(uid);
  }

  Future<void> _awaitFirebaseLogout(String? uid) async {
    // Some plugin versions update currentUser before completing signOut and
    // do not replay the matching event to a new listener.
    if (uid == null || _auth.currentUser?.uid != uid) return;
    await _auth
        .authStateChanges()
        .where((u) => u?.uid != uid)
        .timeout(_logoutTimeout)
        .first;
  }

  Future<void> _deleteFirebaseUserSafely(User user, int memberId) async {
    try {
      await user.delete().timeout(_logoutTimeout);
      await _awaitFirebaseLogout(user.uid);
    } catch (e, st) {
      _report(e, st);
      if (!_isCurrent(user.uid) || appUser?.id != memberId) return;
      try {
        await _signOut(user.uid);
      } catch (e, st) {
        _report(e, st);
      }
    }
  }

  bool isLoggined() => _auth.currentUser != null;

  /// Whether the server signs phones in one by one, which lets them share a
  /// roster. Remembered, for an older one is not to be asked at every start.
  bool get listsDevices => _box.read<bool>(_listsDevicesKey) ?? false;
  set listsDevices(bool value) {
    if (value != listsDevices) {
      unawaited(_box.write(_listsDevicesKey, value).catchError((_) {}));
    }
  }

  /// Set once the server ended the sign-in of an account in use. The screens
  /// then leave it with [leaveEndedSession] and say why.
  final sessionEnd = Rxn<SessionEnd>();

  void endedByServer(SessionEnd end) {
    // A new sign-in that is turned down is the login page's to explain.
    if (appUser != null) sessionEnd.value = end;
  }

  /// Signs out on this phone alone: the server is done with it.
  Future<void> leaveEndedSession() async {
    final uid = _profileUid;
    // The account's pushes are not for this phone any more.
    await _unregisterDeviceSafely();
    if (!_isCurrent(uid)) throw StateError('Account changed while leaving it');
    if (Get.isRegistered<ApiClient>()) {
      Get.find<ApiClient>().invalidateSession();
    }
    await _signOut(uid);
    if (!await _finishLogout()) {
      throw StateError('Account changed while leaving it');
    }
  }

  Future<RequestResult<AppUser>> _loadCurrentUser() {
    if (_currentUserLoader != null) return _currentUserLoader();
    return Get.find<ApiClient>().getCurrentUser();
  }
}
