// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/login/bindings/login_binding.dart';
import 'package:duty_it/app/modules/login/controllers/login_view_controller.dart';
import 'package:duty_it/app/modules/login/models/login_result.dart';
import 'package:duty_it/app/modules/login/views/login_view.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/views/notification_filter_view.dart';
import 'package:duty_it/app/modules/splash/controllers/splash_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:duty_it/app/services/auth/models/social_login_result.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

class _Auth extends GetxService implements AuthService {
  @override
  final sessionEnd = Rxn<SessionEnd>();

  _Auth(this.currentUid, this.signIn, this.signOut);
  final String? Function() currentUid;
  final void Function() signIn;
  final void Function() signOut;

  @override
  bool isLoggined() => profileUid != null;
  @override
  String? get profileUid => currentUid();
  @override
  Future<SocialLoginResult> socialLogin(SocialProvider provider) async {
    signIn();
    return SocialLoginSuccess();
  }

  @override
  Future<void> logout() async => signOut();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api extends ApiClient {
  _Api(this.read, this.loginSucceeds);
  final void Function() read;
  final bool Function() loginSucceeds;
  Completer<RequestResult<LoginResult>>? pending;
  @override
  void onInit() {}

  @override
  Future<RequestResult<List<Company>>> getBookmarkedCompanies() async =>
      RequestSuccess([]);

  @override
  Future<RequestResult<List<VolunteerOrganization>>>
  searchVolunteerOrganizations({String? keyword, int size = 20}) async =>
      RequestSuccess([]);

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async {
    read();
    return RequestSuccess([]);
  }

  @override
  Future<RequestResult<LoginResult>> loginAndRefreshToken() async =>
      pending?.future ??
      (loginSucceeds()
          ? RequestSuccess(
              const LoginResult(accessToken: 'fixture', user: AppUser(id: 1)),
            )
          : RequestFail(null));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const widgets = MethodChannel(HomeWidgetPlatform.channelName);
  const analytics = MethodChannel('plugins.flutter.io/firebase_analytics');
  const logEventChannel =
      'dev.flutter.pigeon.firebase_analytics_platform_interface.FirebaseAnalyticsHostApi.logEvent';
  String? uid;
  var reads = 0;
  var permissions = 0;
  var loginSucceeds = true;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(widgets, (_) async => null);
    messenger.setMockMethodCallHandler(analytics, (_) async => null);
    messenger.setMockMessageHandler(
      logEventChannel,
      (_) async => const StandardMessageCodec().encodeMessage([null]),
    );
    PackageInfo.setMockInitialValues(
      appName: '듀잇',
      packageName: 'com.dutyit.app',
      version: '1.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await Future.wait(SplashViewController.storageBoxNames.map(LocalBox.init));
  });
  tearDownAll(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(widgets, null);
    messenger.setMockMethodCallHandler(analytics, null);
    messenger.setMockMessageHandler(logEventChannel, null);
  });
  setUp(() {
    Get.reset();
    Get.testMode = true;
    uid = null;
    reads = 0;
    permissions = 0;
    loginSucceeds = true;
  });
  tearDown(Get.reset);

  void bindServices() {
    if (!Get.isRegistered<AuthService>()) {
      Get.put<AuthService>(
        _Auth(() => uid, () => uid = 'A', () => uid = null),
        permanent: true,
      );
    }
    if (!Get.isRegistered<ApiClient>()) {
      Get.put<ApiClient>(
        _Api(() => reads++, () => loginSucceeds),
        permanent: true,
      );
    }
  }

  Future<void> mount(WidgetTester tester, NotificationFilterMode mode) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        initialRoute: Routes.MAIN,
        builder: (_, child) =>
            Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
        getPages: [
          GetPage(
            name: Routes.MAIN,
            binding: BindingsBuilder(() {
              bindServices();
              Get.put<MainViewController>(MainViewController());
            }),
            page: () => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => Get.toNamed(
                      Routes.NOTIFICATION_FILTER,
                      arguments: mode,
                    ),
                    child: const Text('알림 설정 열기'),
                  ),
                  TextButton(
                    onPressed: () => Get.toNamed(Routes.LOGIN),
                    child: const Text('일반 로그인'),
                  ),
                ],
              ),
            ),
          ),
          GetPage(
            name: Routes.LOGIN,
            page: () => const LoginView(),
            binding: LoginBinding(),
          ),
          GetPage(
            name: Routes.NOTIFICATION_FILTER,
            page: () => const NotificationFilterView(),
            binding: BindingsBuilder(
              () => Get.put<NotificationFilterController>(
                NotificationFilterController(
                  currentUid: () => uid,
                  requestPermission: () async {
                    permissions++;
                    return PermissionStatus.granted;
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  Future<void> finishLogin(WidgetTester tester) async {
    // A finished login shows its check briefly, then leaves.
    await tester.pump();
    await tester.pump(LoginViewController.successHold);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'guest entry opens the existing login screen without fetching or requesting permission; cancelling returns home',
    (tester) async {
      await mount(tester, NotificationFilterMode.event);
      await tester.tap(find.text('알림 설정 열기'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginView), findsOneWidget);
      expect(Get.arguments, NotificationFilterMode.event);
      expect(find.text('알림 조건을 불러오지 못했어요.'), findsNothing);
      expect(reads, 0);
      expect(permissions, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, Routes.MAIN);
      expect(find.byType(NotificationFilterView), findsNothing);
      await finish(tester);
    },
  );

  for (final mode in NotificationFilterMode.values) {
    testWidgets('successful login resumes $mode in place of the login screen', (
      tester,
    ) async {
      await mount(tester, mode);
      await tester.tap(find.text('알림 설정 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Google로 계속하기'));
      await finishLogin(tester);
      expect(Get.currentRoute, Routes.NOTIFICATION_FILTER);
      expect(Get.arguments, mode);
      expect(find.text(mode.title), findsOneWidget);
      expect(find.text('다시 시도'), findsNothing);
      expect(reads, 1);
      expect(permissions, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, Routes.MAIN);
      await finish(tester);
    });
  }

  testWidgets('failed server login does not resume protected settings', (
    tester,
  ) async {
    loginSucceeds = false;
    await mount(tester, NotificationFilterMode.event);
    await tester.tap(find.text('알림 설정 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google로 계속하기'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(Get.currentRoute, Routes.LOGIN);
    expect(reads, 0);
    expect(permissions, 0);
    await finish(tester);
  });

  testWidgets('a login the server fails can be tried again later', (
    tester,
  ) async {
    loginSucceeds = false;
    await mount(tester, NotificationFilterMode.event);
    await tester.tap(find.text('일반 로그인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google로 계속하기'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(Get.currentRoute, Routes.MAIN);

    // The app is still a guest's, and the login screen does not close itself.
    expect(Get.find<AuthService>().isLoggined(), isFalse);
    loginSucceeds = true;
    await tester.tap(find.text('일반 로그인'));
    await tester.pumpAndSettle();
    expect(Get.currentRoute, Routes.LOGIN);
    await tester.tap(find.text('Google로 계속하기'));
    await finishLogin(tester);
    expect(Get.currentRoute, Routes.MAIN);
    expect(Get.find<AuthService>().isLoggined(), isTrue);
    await finish(tester);
  });

  testWidgets('ordinary login returns to the screen that opened it', (
    tester,
  ) async {
    await mount(tester, NotificationFilterMode.event);
    final main = Get.find<MainViewController>();
    await tester.tap(find.text('일반 로그인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google로 계속하기'));
    await finishLogin(tester);
    expect(Get.currentRoute, Routes.MAIN);
    // The screen below stays as it was instead of the app starting over.
    expect(Get.find<MainViewController>(), same(main));
    expect(reads, 0);
    expect(permissions, 0);
    await finish(tester);
  });

  testWidgets('a restored session survives an already-open login screen', (
    tester,
  ) async {
    await mount(tester, NotificationFilterMode.event);
    await tester.tap(find.text('일반 로그인'));
    await tester.pumpAndSettle();
    uid = 'restored';
    await tester.tap(find.text('Google로 계속하기'));
    await finishLogin(tester);
    expect(uid, 'restored');
    expect(Get.currentRoute, Routes.MAIN);
    await finish(tester);
  });

  testWidgets('a delayed failed login cannot sign out a newer account', (
    tester,
  ) async {
    await mount(tester, NotificationFilterMode.event);
    final api = Get.find<ApiClient>() as _Api;
    final pending = api.pending = Completer<RequestResult<LoginResult>>();
    await tester.tap(find.text('일반 로그인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google로 계속하기'));
    await tester.pump();
    expect(uid, 'A');
    uid = 'B';
    pending.complete(RequestFail(null));
    await tester.pumpAndSettle();
    expect(uid, 'B');
    expect(reads, 0);
    await finish(tester);
  });

  testWidgets('an account switch during the check does not open settings', (
    tester,
  ) async {
    await mount(tester, NotificationFilterMode.event);
    await tester.tap(find.text('알림 설정 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google로 계속하기'));
    await tester.pump();
    expect(Get.find<LoginViewController>().succeeded, isTrue);
    uid = 'B';
    await finishLogin(tester);
    expect(Get.currentRoute, Routes.LOGIN);
    expect(reads, 0);
    expect(Get.find<LoginViewController>().isLogining, isFalse);
    await finish(tester);
  });

  testWidgets('signed-in entry opens settings directly', (tester) async {
    uid = 'A';
    await mount(tester, NotificationFilterMode.event);
    await tester.tap(find.text('알림 설정 열기'));
    await tester.pumpAndSettle();
    expect(Get.currentRoute, Routes.NOTIFICATION_FILTER);
    expect(reads, 1);
    expect(find.byType(LoginView), findsNothing);
    expect(permissions, 0);
    await finish(tester);
  });
}
