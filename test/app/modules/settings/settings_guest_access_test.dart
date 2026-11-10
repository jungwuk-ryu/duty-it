import 'dart:io';

import 'package:duty_it/app/core/models/app_user.dart';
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
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

class _Auth extends AuthService {
  bool signedIn = false;
  int profileLoads = 0;

  @override
  // Keep this fixture independent of Firebase and account storage.
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => signedIn;

  @override
  Future<AppUser?> ensureAppUserLoaded() async {
    profileLoads++;
    return signedIn ? const AppUser(id: 1) : null;
  }
}

class _Calendar extends GetxService implements CalendarService {
  int permissionRequests = 0;

  @override
  Future<bool> checkPermission() async => true;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return true;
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
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  const permissionChannel = MethodChannel(
    'flutter.baseflow.com/permissions/methods',
  );
  final directory = Directory.systemTemp.createTempSync('duit-guest-settings-');
  late _Auth auth;
  late _Calendar calendar;
  late _Main main;
  late AppSettingsService settings;
  late List<String> notificationPermissionCalls;

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (_) async => directory.path);
    await GetStorage.init(AppSettingsService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    Get.testMode = true;
    await GetStorage(AppSettingsService.storageBoxName).erase();
    auth = Get.put<AuthService>(_Auth()) as _Auth;
    calendar = Get.put<CalendarService>(_Calendar()) as _Calendar;
    main = Get.put<MainViewController>(_Main()) as _Main;
    settings = Get.put(AppSettingsService());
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

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, null);
  });

  Widget app() => GetMaterialApp(
    theme: AppTheme.light,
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
    ],
  );

  testWidgets(
    'guests can open app settings and change local calendar settings',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.tap(find.text('앱 설정'));
      await tester.pumpAndSettle();

      expect(Get.currentRoute, Routes.SETTINGS);
      expect(main.drawerClosures, 1);
      expect(find.text('알림 설정'), findsNothing);
      expect(find.text('기본 캘린더 일정을 듀잇 캘린더에서 보기'), findsOneWidget);
      expect(find.text('개인 정보 처리 방침'), findsOneWidget);
      expect(find.text('오픈소스 라이선스'), findsOneWidget);
      expect(find.text('문의 메일 : contact@dutyit.net'), findsOneWidget);
      expect(auth.profileLoads, 0);
      expect(notificationPermissionCalls, isEmpty);

      await tester.tap(find.byType(AppToggleButton));
      await tester.pumpAndSettle();
      expect(settings.includeDeviceEvents.value, isFalse);
      await tester.tap(find.byType(AppToggleButton));
      await tester.pumpAndSettle();
      expect(settings.includeDeviceEvents.value, isTrue);
      expect(calendar.permissionRequests, 1);
      expect(auth.profileLoads, 0);
      expect(notificationPermissionCalls, isEmpty);

      await tester.tap(find.text('오픈소스 라이선스'));
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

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

  testWidgets(
    'notification settings cannot be opened directly by a guest',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.tap(find.text('앱 설정'));
      await tester.pumpAndSettle();

      await Get.find<SettingsViewController>().openNotificationSettings();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, Routes.SETTINGS);
      expect(auth.profileLoads, 0);
      expect(notificationPermissionCalls, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
