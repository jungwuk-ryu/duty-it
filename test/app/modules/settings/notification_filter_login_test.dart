// ignore_for_file: depend_on_referenced_packages

import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/login/bindings/login_binding.dart';
import 'package:duty_it/app/modules/login/models/login_result.dart';
import 'package:duty_it/app/modules/login/views/login_view.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/views/notification_filter_view.dart';
import 'package:duty_it/app/modules/splash/controllers/splash_view_controller.dart';
import 'package:duty_it/app/modules/splash/views/splash_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/models/social_login_result.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

class _Auth extends GetxService implements AuthService {
  _Auth(this.signedIn, this.signIn);
  final bool Function() signedIn;
  final void Function() signIn;

  @override
  bool isLoggined() => signedIn();
  @override
  Future<SocialLoginResult> socialLogin(SocialProvider provider) async {
    signIn();
    return SocialLoginSuccess();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api extends ApiClient {
  _Api(this.read, this.loginSucceeds);
  final void Function() read;
  final bool Function() loginSucceeds;
  @override
  void onInit() {}

  @override
  Future<RequestResult<List<NotificationCompany>>>
  getBookmarkedCompanies() async => RequestSuccess([]);

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async {
    read();
    return RequestSuccess([]);
  }

  @override
  Future<RequestResult<LoginResult>> loginAndRefreshToken() async =>
      loginSucceeds()
      ? RequestSuccess(
          const LoginResult(accessToken: 'fixture', user: AppUser(id: 1)),
        )
      : RequestFail(null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const analytics = MethodChannel('plugins.flutter.io/firebase_analytics');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const logEventChannel =
      'dev.flutter.pigeon.firebase_analytics_platform_interface.FirebaseAnalyticsHostApi.logEvent';
  late Directory storage;
  String? uid;
  var reads = 0;
  var permissions = 0;
  var loginSucceeds = true;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    storage = await Directory.systemTemp.createTemp('duit-login-return-');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(analytics, (_) async => null);
    messenger.setMockMessageHandler(
      logEventChannel,
      (_) async => const StandardMessageCodec().encodeMessage([null]),
    );
    messenger.setMockMethodCallHandler(paths, (_) async => storage.path);
    PackageInfo.setMockInitialValues(
      appName: '듀잇',
      packageName: 'com.dutyit.app',
      version: '1.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await Future.wait(
      SplashViewController.storageBoxNames.map(GetStorage.init),
    );
  });
  tearDownAll(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(analytics, null);
    messenger.setMockMessageHandler(logEventChannel, null);
    messenger.setMockMethodCallHandler(paths, null);
    await storage.delete(recursive: true);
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
        _Auth(() => uid != null, () => uid = 'A'),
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
            name: Routes.SPLASH,
            page: () => const SplashView(),
            binding: BindingsBuilder(() {
              bindServices();
              Get.put<SplashViewController>(SplashViewController());
            }),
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
    // Splash initialization starts in onReady (a post-frame callback), then
    // waits one second before rebuilding the main navigation stack.
    for (var frame = 0; frame < 4; frame++) {
      // GetStorage was initialized outside the fake clock in setUpAll.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(seconds: 1));
    }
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
    testWidgets(
      'successful login resumes $mode after the real splash and main controller reset',
      (tester) async {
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
      },
    );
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

  testWidgets('ordinary login keeps its normal home destination', (
    tester,
  ) async {
    await mount(tester, NotificationFilterMode.event);
    await tester.tap(find.text('일반 로그인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Google로 계속하기'));
    await finishLogin(tester);
    expect(Get.currentRoute, Routes.MAIN);
    expect(reads, 0);
    expect(permissions, 0);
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
