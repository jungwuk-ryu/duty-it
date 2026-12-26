import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/settings/controllers/settings_view_controller.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_firebase_auth.dart';

class FakeApiClient extends ApiClient {
  FakeApiClient({required this.onUpdateUserSettings});

  final Future<RequestResult<AppUser>> Function(AlarmSettings)
  onUpdateUserSettings;

  @override
  void onInit() {}

  @override
  Future<RequestResult<AppUser>> updateUserSettings(
    AlarmSettings alarmSettings,
  ) {
    return onUpdateUserSettings(alarmSettings);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const authBoxName = 'settingsAuthServiceTestBox';

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (methodCall) async {
          if (methodCall.method == 'HapticFeedback.vibrate') {
            return null;
          }
          return null;
        });

    await LocalBox.init(authBoxName);
  });

  setUp(() async {
    Get.reset();
    await LocalBox(authBoxName).erase();
  });

  tearDown(Get.reset);

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  test(
    'toggleBookmarkNoti hydrates missing user before updating settings',
    () async {
      AlarmSettings? capturedAlarmSettings;
      final auth = FakeFirebaseAuth()..signInAs('A');
      addTearDown(auth.changes.close);

      Get.put(
        AuthService(
          firebaseAuth: auth,
          currentUserLoader: () async => RequestSuccess(
            const AppUser(
              id: 3,
              autoAddBookmarkToCalendar: true,
              alarmSettings: AlarmSettings(bookmark: false),
            ),
          ),
          storageFactory: (_) => LocalBox(authBoxName),
        ),
      );
      Get.put<ApiClient>(
        FakeApiClient(
          onUpdateUserSettings: (alarmSettings) async {
            capturedAlarmSettings = alarmSettings;
            return RequestSuccess(AppUser(id: 3, alarmSettings: alarmSettings));
          },
        ),
      );

      final controller = SettingsViewController();

      await controller.toggleBookmarkNoti();

      expect(capturedAlarmSettings?.bookmark, isTrue);
    },
  );
}
