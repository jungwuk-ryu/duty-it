import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/login/models/login_result.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/models/social_login_result.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:lottie/lottie.dart';

class LoginViewController extends GetxController {
  /// How long a finished login shows its check before the screen closes.
  static const successHold = Duration(milliseconds: 420);

  NotificationFilterMode? _notificationFilterMode;
  SessionEnd? _sessionEnd;
  bool _loginStarted = false;
  final Rxn<SocialProvider> _activeProvider = Rxn<SocialProvider>();
  final RxBool _succeeded = false.obs;

  /// The provider being signed in with, or null while no login runs.
  SocialProvider? get activeProvider => _activeProvider.value;
  bool get isLogining => activeProvider != null;

  /// Whether the login finished and the screen is about to close.
  bool get succeeded => _succeeded.value;

  // Neither starting a provider nor completing sign-in depends on analytics.
  void _track(Future<void> Function(FirebaseAnalytics) send) {
    Future.sync(() => send(FirebaseAnalytics.instance)).ignore();
  }

  @override
  void onInit() {
    super.onInit();
    final arguments = Get.arguments;
    if (arguments is NotificationFilterMode) {
      _notificationFilterMode = arguments;
    } else if (arguments is SessionEnd) {
      _sessionEnd = arguments;
    }
  }

  /// Why the person is here again, null for one who came to sign in.
  String? get reason {
    final end = _sessionEnd;
    if (end == null) return null;
    final hasRoster =
        Get.isRegistered<DutyStore>() &&
        Get.find<DutyStore>().roster.value.firstDay != null;
    return hasRoster ? '${end.message} 근무표는 이 기기에 그대로 있어요.' : end.message;
  }

  @override
  void onReady() {
    super.onReady();
    if (isClosed) return;

    if (!_loginStarted && Get.find<AuthService>().isLoggined()) {
      _leave();
      return;
    }

    AssetLottie(Assets.lottie.loadingDots).load().ignore();
  }

  /// Leaves without signing in.
  void close() => _pop();

  Future<void> onLoginButtonTap(SocialProvider provider) async {
    if (isClosed || isLogining) return;
    final service = Get.find<AuthService>();
    // Firebase may have restored an existing installation while the login
    // page was open. Do not sign that account out to open a provider.
    if (service.isLoggined()) {
      _leave();
      return;
    }
    _loginStarted = true;
    _activeProvider.value = provider;
    HapticFeedback.lightImpact().ignore();
    _track(
      (analytics) => analytics.logLogin(loginMethod: provider.displayName),
    );

    String? signedIn;
    try {
      final result = await service.socialLogin(provider);

      switch (result) {
        case SocialLoginSuccess():
          final uid = service.profileUid;
          if (service.isClosed || uid == null) return;
          final RequestResult<LoginResult> rp = await Get.find<ApiClient>()
              .loginAndRefreshToken();
          // A failed request for a previous login must not log out the
          // replacement account, or open its protected settings.
          if (service.isClosed || service.profileUid != uid) return;

          if (rp is RequestSuccess) {
            signedIn = uid;
            _track(
              (analytics) => analytics.logEvent(
                name: "login_success",
                parameters: {'provider': provider.displayName},
              ),
            );
          } else {
            var fail = rp as RequestFail;
            AppUtils.showSnackBar(
              fail.serverFail?.message ?? '로그인하지 못했어요. 다시 시도해 주세요.',
            );
            _track(
              (analytics) => analytics.logEvent(
                name: "login_fail",
                parameters: {'provider': provider.displayName},
              ),
            );
            // Firebase has the account signed in by now. Left at that, the app
            // would show it as logged in, with no way to log in again.
            await service.logout();
          }
        case SocialLoginFail r:
          AppUtils.showSnackBar(r.reason);
      }
    } catch (e, s) {
      AppUtils.showSnackBar("로그인 중 오류가 발생하였습니다.");
      reportError('Login failed (${provider.name}, ${e.runtimeType})', s);
      _track(
        (analytics) => analytics.logEvent(
          name: "login_error",
          parameters: {
            'provider': provider.displayName,
            'error': '${e.runtimeType}',
          },
        ),
      );
    } finally {
      if (signedIn == null && !isClosed) _activeProvider.value = null;
    }

    if (signedIn != null && !isClosed) await _finish(service, signedIn);
  }

  Future<void> _finish(AuthService service, String uid) async {
    _succeeded.value = true;
    HapticFeedback.mediumImpact().ignore();
    // The check registers before the screen flows back.
    await Future<void>.delayed(successHold);
    if (isClosed) return;
    if (service.isClosed || service.profileUid != uid) {
      _succeeded.value = false;
      _activeProvider.value = null;
      return;
    }
    _leave();
  }

  // Resumes the notification settings that asked for login in its place, or
  // returns to the screen that opened login, which reloads for the account.
  void _leave() {
    final mode = _notificationFilterMode;
    if (mode == null) {
      _pop();
      return;
    }
    if (Get.isSnackbarOpen) Get.closeAllSnackbars();
    Get.offNamed(Routes.NOTIFICATION_FILTER, arguments: mode);
  }

  void _pop() {
    // Get.back would only close an open snackbar and keep this screen.
    if (Get.isSnackbarOpen) Get.closeAllSnackbars();
    final navigator = Get.key.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    } else {
      Get.offAllNamed(Routes.MAIN);
    }
  }
}
