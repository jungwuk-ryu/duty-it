import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/login/models/login_result.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/models/social_login_result.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:lottie/lottie.dart';

class LoginViewController extends GetxController {
  /// How long a finished login shows its check before the screen closes.
  static const successHold = Duration(milliseconds: 420);

  NotificationFilterMode? _notificationFilterMode;
  bool _loginStarted = false;
  final Rxn<SocialProvider> _activeProvider = Rxn<SocialProvider>();
  final RxBool _succeeded = false.obs;

  /// The provider being signed in with, or null while no login runs.
  SocialProvider? get activeProvider => _activeProvider.value;
  bool get isLogining => activeProvider != null;

  /// Whether the login finished and the screen is about to close.
  bool get succeeded => _succeeded.value;

  final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;

  @override
  void onInit() {
    super.onInit();
    final arguments = Get.arguments;
    if (arguments is NotificationFilterMode) {
      _notificationFilterMode = arguments;
    }
  }

  @override
  void onReady() {
    super.onReady();
    if (isClosed) return;

    if (!_loginStarted && Get.find<AuthService>().isLoggined()) {
      _leave();
      return;
    }

    AssetLottie(Assets.lottie.loadingDots).load();
  }

  /// Leaves without signing in.
  void close() => _pop();

  Future<void> onLoginButtonTap(SocialProvider provider) async {
    if (isLogining) return;
    _loginStarted = true;
    _activeProvider.value = provider;
    HapticFeedback.lightImpact();

    _analytics.logLogin(loginMethod: provider.displayName);

    var signedIn = false;
    try {
      var service = Get.find<AuthService>();
      var result = await service.socialLogin(provider);

      switch (result) {
        case SocialLoginSuccess():
          var apiClient = Get.find<ApiClient>();
          RequestResult<LoginResult> rp = await apiClient
              .loginAndRefreshToken();

          if (rp is RequestSuccess) {
            signedIn = true;
            _analytics.logEvent(
              name: "login_success",
              parameters: {'provider': provider.displayName},
            );
          } else {
            var fail = rp as RequestFail;
            AppUtils.showSnackBar(
              fail.serverFail?.message ?? '로그인하지 못했어요. 다시 시도해 주세요.',
            );
            _analytics.logEvent(
              name: "login_fail",
              parameters: {'provider': provider.displayName},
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

      if (kDebugMode) {
        AppUtils.showSnackBar("$e");
        AppUtils.showSnackBar("$s");
      }

      FirebaseCrashlytics.instance.recordError(
        e,
        s,
        fatal: false,
        information: ['provider: ${provider.name}'],
      );

      _analytics.logEvent(
        name: "login_error",
        parameters: {'provider': provider.displayName, 'error': e.toString()},
      );
    } finally {
      if (!signedIn && !isClosed) _activeProvider.value = null;
    }

    if (signedIn) await _finish();
  }

  Future<void> _finish() async {
    _succeeded.value = true;
    HapticFeedback.mediumImpact();
    // The check registers before the screen flows back.
    await Future<void>.delayed(successHold);
    if (!isClosed) _leave();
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
