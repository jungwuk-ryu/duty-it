import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_settings_controller.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Settings extends NotificationSettingsController {
  @override
  // Loaded by hand, without device permissions or the account.
  // ignore: must_call_super
  void onInit() {}
}

class _Auth extends AuthService {
  @override
  // Keep this fixture independent of Firebase and account storage.
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => true;

  @override
  AppUser? get appUser =>
      const AppUser(id: 1, alarmSettings: AlarmSettings(push: true));

  @override
  Future<AppUser?> ensureAppUserLoaded() async => appUser;
}

class _Api extends ApiClient {
  @override
  void onInit() {}

  List<NotificationSubscription> saved = [];
  final deleted = <int>[];

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess([
    for (final subscription in saved)
      if (type == null || subscription.type == type) subscription,
  ]);

  @override
  Future<RequestResult<bool>> deleteSubscription(int subscriptionId) async {
    deleted.add(subscriptionId);
    saved = [
      for (final subscription in saved)
        if (subscription.id != subscriptionId) subscription,
    ];
    return RequestSuccess(true);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const permissionChannel = MethodChannel(
    'flutter.baseflow.com/permissions/methods',
  );
  const denied = 0, granted = 1;
  late int notifications;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    notifications = granted;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          permissionChannel,
          (_) async => notifications,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissionChannel, null);
    Get.reset();
  });

  testWidgets('the push switch follows the phone’s own setting', (
    tester,
  ) async {
    notifications = denied;
    Get.put<ApiClient>(_Api());
    Get.put<AuthService>(_Auth());
    final settings = Get.put(NotificationSettingsController());
    await tester.pump();
    expect(settings.pushNoti, isFalse);

    // Turned on in the phone's settings, and back.
    notifications = granted;
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(settings.pushNoti, isTrue);
  });

  testWidgets('conditions saved before a save failed show once back', (
    tester,
  ) async {
    final api = Get.put<ApiClient>(_Api()) as _Api;
    Get.put<AuthService>(_Auth());
    final settings = Get.put<NotificationSettingsController>(_Settings());
    await tester.pumpWidget(
      GetMaterialApp(
        home: const Scaffold(body: Text('알림 설정')),
        getPages: [
          GetPage(
            name: Routes.NOTIFICATION_FILTER,
            page: () => const Scaffold(body: Text('맞춤 알림 조건')),
          ),
        ],
      ),
    );
    settings.openCustomFilter(NotificationFilterMode.job);
    await tester.pumpAndSettle();
    expect(find.text('맞춤 알림 조건'), findsOneWidget);

    // One condition of two is saved, and the person goes back.
    api.saved = const [
      NotificationSubscription(
        id: 4,
        type: NotificationSubscriptionType.jobKeyword,
        keyword: '간호사',
      ),
    ];
    Get.key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(settings.jobCustomCount, 1);
  });

  test('job alerts turned off here are off on each company’s page', () async {
    final api = Get.put<ApiClient>(_Api()) as _Api;
    api.saved = const [
      NotificationSubscription(
        id: 4,
        type: NotificationSubscriptionType.jobKeyword,
        keyword: '간호사',
      ),
      NotificationSubscription(
        id: 5,
        type: NotificationSubscriptionType.jobCompany,
        company: NotificationCompany(id: 7, name: '한빛병원'),
      ),
    ];
    final companies = Get.put(
      CompanyService(
        api: () => api,
        currentUid: () => 'nurse-a',
        log: (_, _) {},
        showMessage: (_, {mainButton}) {},
      ),
    );
    await companies.loadAlerts();
    expect(companies.hasAlert(7), isTrue);
    final settings = Get.put<NotificationSettingsController>(_Settings());
    settings.subscriptions.assignAll(api.saved);

    await settings.toggleJobCustomNoti();
    await pumpEventQueue();

    expect(api.deleted, [4, 5]);
    expect(settings.jobCustomNoti, isFalse);
    expect(companies.hasAlert(7), isFalse);
  });
}
