import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_settings_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Settings extends NotificationSettingsController {
  @override
  // Loaded by hand, without device permissions or the account.
  // ignore: must_call_super
  void onInit() {}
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

  setUp(() {
    Get.reset();
    Get.testMode = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    Get.reset();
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
