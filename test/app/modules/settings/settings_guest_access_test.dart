import 'dart:async';

import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_category_section.dart';
import 'package:duty_it/app/modules/settings/bindings/settings_binding.dart';
import 'package:duty_it/app/modules/settings/controllers/settings_view_controller.dart';
import 'package:duty_it/app/modules/settings/views/settings_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/theme_mode_service.dart';
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../helpers/shown_text.dart';

class _Auth extends AuthService {
  bool signedIn = false;
  final profile = Rxn<AppUser>();
  int profileLoads = 0;

  @override
  // Keep this fixture independent of Firebase and account storage.
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => signedIn;

  @override
  AppUser? get appUser => profile.value;

  @override
  Future<AppUser?> ensureAppUserLoaded() async {
    profileLoads++;
    return signedIn ? const AppUser(id: 1) : null;
  }
}

class _Calendar extends GetxService implements CalendarService {
  int permissionRequests = 0;
  Future<bool> Function()? check;
  Completer<bool>? request;

  @override
  Future<bool> checkPermission() async => check?.call() ?? true;

  @override
  Future<bool> isRefusedForGood() async => false;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return request?.future ?? true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Main extends GetxController implements MainViewController {
  int drawerClosures = 0;

  @override
  void closeEndDrawer() => drawerClosures++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const permissionChannel = MethodChannel(
    'flutter.baseflow.com/permissions/methods',
  );
  late _Auth auth;
  late _Calendar calendar;
  late _Main main;
  late AppSettingsService settings;
  late ThemeModeService themeMode;
  late List<String> notificationPermissionCalls;

  setUpAll(() async {
    PackageInfo.setMockInitialValues(
      appName: '듀잇',
      packageName: 'com.dutyit.app',
      version: '1.6.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await LocalBox.init(AppSettingsService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await LocalBox(AppSettingsService.storageBoxName).erase();
    auth = Get.put<AuthService>(_Auth()) as _Auth;
    calendar = Get.put<CalendarService>(_Calendar()) as _Calendar;
    main = Get.put<MainViewController>(_Main()) as _Main;
    settings = Get.put(AppSettingsService());
    themeMode = Get.put(
      ThemeModeService(LocalBox(AppSettingsService.storageBoxName)),
    );
    notificationPermissionCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissionChannel, (call) async {
          notificationPermissionCalls.add(call.method);
          return 1; // Granted notification status for signed-in settings.
        });
  });

  tearDown(() {
    Get.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissionChannel, null);
  });

  Widget app() => GetMaterialApp(
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: themeMode.mode,
    home: const Scaffold(body: DrawerCategorySection()),
    getPages: [
      GetPage(
        name: Routes.SETTINGS,
        page: () => const SettingsView(),
        binding: SettingsBinding(),
      ),
      GetPage(
        name: Routes.NOTIFICATION_SETTINGS,
        page: () => const Scaffold(body: Text('알림 설정 화면')),
      ),
      GetPage(
        name: Routes.LOGIN,
        page: () => const Scaffold(body: Text('로그인 화면')),
      ),
      GetPage(
        name: Routes.ACCOUNT,
        page: () => const Scaffold(body: Text('계정 설정 화면')),
      ),
    ],
  );

  test('permission loss does not overwrite a saved calendar choice', () async {
    settings.includeDeviceEvents.value = true;
    calendar.check = () async => false;
    final controller = Get.put(SettingsViewController());
    await pumpEventQueue();
    expect(controller.includeDeviceEvents, isFalse);
    expect(settings.includeDeviceEvents.value, isTrue);
    final box = LocalBox(AppSettingsService.storageBoxName);
    expect(box.read('include_device_events'), isTrue);

    await controller.toggleIncludeDeviceEvents();
    expect(controller.includeDeviceEvents, isTrue);
    expect(calendar.permissionRequests, 1);
  });

  test('a failed calendar plugin leaves the stored setting intact', () async {
    settings.includeDeviceEvents.value = true;
    calendar.check = () async => throw MissingPluginException();
    Get.put(SettingsViewController());
    await pumpEventQueue();
    expect(settings.includeDeviceEvents.value, isTrue);
  });

  test('a late permission result cannot change a retired screen', () async {
    settings.includeDeviceEvents.value = false;
    final controller = Get.put(SettingsViewController());
    calendar.request = Completer<bool>();
    final pending = controller.toggleIncludeDeviceEvents();
    await controller.toggleIncludeDeviceEvents();
    expect(calendar.permissionRequests, 1);
    await Get.delete<SettingsViewController>();
    calendar.request!.complete(true);
    await pending;
    expect(settings.includeDeviceEvents.value, isFalse);
  });

  testWidgets(
    'guests can open app settings and change local calendar settings',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.tap(find.text('앱 설정'));
      await tester.pumpAndSettle();

      expect(Get.currentRoute, Routes.SETTINGS);
      expect(main.drawerClosures, 1);
      expect(find.text('알림 설정'), findsNothing);
      expect(find.text('휴대폰 캘린더 일정 보기'), findsOneWidget);
      expect(find.text('개인정보 처리방침'), findsOneWidget);
      expect(find.text('오픈소스 라이선스'), findsOneWidget);
      expect(find.text('문의하기'), findsOneWidget);
      expect(findText('contact@dutyit.net'), findsOneWidget);
      expect(auth.profileLoads, 0);
      expect(notificationPermissionCalls, isEmpty);

      // A tap on the switch lands on its row, which owns the gesture.
      await tester.tap(find.byType(AppToggleButton), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(settings.includeDeviceEvents.value, isFalse);
      await tester.tap(find.byType(AppToggleButton), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(settings.includeDeviceEvents.value, isTrue);
      expect(calendar.permissionRequests, 1);

      // The whole row is the switch, and reads as one to screen readers.
      final semantics = tester.ensureSemantics();
      await tester.tap(find.text('휴대폰 캘린더 일정 보기'));
      await tester.pumpAndSettle();
      expect(settings.includeDeviceEvents.value, isFalse);
      expect(
        tester.getSemantics(find.text('휴대폰 캘린더 일정 보기')),
        matchesSemantics(
          label: '휴대폰 캘린더 일정 보기\n듀잇 캘린더에 함께 표시돼요',
          hasToggledState: true,
          isToggled: false,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      semantics.dispose();
      await tester.tap(find.text('휴대폰 캘린더 일정 보기'));
      await tester.pumpAndSettle();
      expect(settings.includeDeviceEvents.value, isTrue);
      expect(calendar.permissionRequests, 2);
      expect(auth.profileLoads, 0);
      expect(notificationPermissionCalls, isEmpty);

      // The footer sits below the groups, past the first screen.
      await tester.scrollUntilVisible(
        find.text('버전 1.6.0'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('오픈소스 라이선스'));
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('guests can keep the app light or dark, or follow the system', (
    tester,
  ) async {
    Brightness brightness() =>
        Theme.of(tester.element(find.text('테마'))).brightness;

    await tester.pumpWidget(app());
    await tester.tap(find.text('앱 설정'));
    await tester.pumpAndSettle();

    // A fresh install follows the system, which is light under test.
    expect(themeMode.mode, ThemeMode.system);
    expect(findText('기기 설정에 맞춰 바뀌어요'), findsOneWidget);
    expect(brightness(), Brightness.light);

    // Each choice reads as one of a group of radio buttons.
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.text('다크')),
      matchesSemantics(
        label: '다크',
        hasCheckedState: true,
        isChecked: false,
        isInMutuallyExclusiveGroup: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );

    await tester.tap(find.text('다크'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    expect(findText('항상 어두운 화면으로 보여요'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('다크')),
      matchesSemantics(
        label: '다크',
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();

    // The choice outlives the app: the next launch reads it back.
    final box = LocalBox(AppSettingsService.storageBoxName);
    expect(box.read(ThemeModeService.storageKey), 'dark');
    expect(ThemeModeService(box).mode, ThemeMode.dark);

    await tester.tap(find.text('라이트'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    expect(box.read(ThemeModeService.storageKey), 'light');

    await tester.tap(find.text('시스템'));
    await tester.pumpAndSettle();
    expect(themeMode.mode, ThemeMode.system);
    expect(box.read(ThemeModeService.storageKey), 'system');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the profile card invites guests to sign in', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('앱 설정'));
    await tester.pumpAndSettle();

    expect(find.text('로그인하면 맞춤 알림을 받을 수 있어요'), findsOneWidget);
    await tester.tap(find.text('로그인이 필요해요'));
    await tester.pumpAndSettle();
    expect(Get.currentRoute, Routes.LOGIN);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('signing in from here brings the notification settings along', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('앱 설정'));
    await tester.pumpAndSettle();
    expect(find.text('알림 설정'), findsNothing);

    await tester.tap(find.text('로그인이 필요해요'));
    await tester.pumpAndSettle();
    auth
      ..signedIn = true
      ..profile.value = const AppUser(id: 1);
    Get.key.currentState!.pop();
    await tester.pumpAndSettle();

    expect(find.text('로그인이 필요해요'), findsNothing);
    expect(find.text('알림 설정'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the profile card opens account settings for members', (
    tester,
  ) async {
    auth.signedIn = true;
    await tester.pumpWidget(app());
    await tester.tap(find.text('앱 설정'));
    await tester.pumpAndSettle();

    // The profile has not loaded in this fixture, so the card names the
    // account generically rather than showing the API's "?" placeholder.
    expect(find.text('로그인이 필요해요'), findsNothing);
    await tester.tap(find.text('내 계정'));
    await tester.pumpAndSettle();
    expect(Get.currentRoute, Routes.ACCOUNT);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('signed-in users retain access to notification settings', (
    tester,
  ) async {
    auth.signedIn = true;
    await tester.pumpWidget(app());
    await tester.tap(find.text('앱 설정'));
    await tester.pumpAndSettle();

    expect(find.text('알림 설정'), findsOneWidget);
    expect(auth.profileLoads, 1);
    expect(notificationPermissionCalls, ['checkPermissionStatus']);
    await tester.tap(find.text('알림 설정'));
    await tester.pumpAndSettle();
    expect(Get.currentRoute, Routes.NOTIFICATION_SETTINGS);
    expect(find.text('알림 설정 화면'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('notification settings cannot be opened directly by a guest', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('앱 설정'));
    await tester.pumpAndSettle();

    await Get.find<SettingsViewController>().openNotificationSettings();
    await tester.pumpAndSettle();
    expect(Get.currentRoute, Routes.SETTINGS);
    expect(auth.profileLoads, 0);
    expect(notificationPermissionCalls, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
