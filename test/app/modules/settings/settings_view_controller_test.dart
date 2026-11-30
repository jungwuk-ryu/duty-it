import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/modules/settings/controllers/settings_view_controller.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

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
  // Parallel test runs share the system temp root; a shared box file there
  // fails GetStorage's non-blocking lock in whichever run flushes second.
  final storage = Directory.systemTemp.createTempSync('duit-settings-');
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  const authBoxName = 'settingsAuthServiceTestBox';

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (methodCall) async {
          if (methodCall.method == 'getApplicationDocumentsDirectory') {
            return storage.path;
          }
          return null;
        });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (methodCall) async {
          if (methodCall.method == 'HapticFeedback.vibrate') {
            return null;
          }
          return null;
        });

    await GetStorage.init(authBoxName);
  });

  setUp(() async {
    Get.reset();
    await GetStorage(authBoxName).erase();
  });

  tearDown(Get.reset);

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    storage.deleteSync(recursive: true);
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
          storageFactory: (_) => GetStorage(authBoxName),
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
