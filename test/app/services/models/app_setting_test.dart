import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/models/app_setting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const boxName = 'appSettingTestBox';

  setUpAll(() async {
    await LocalBox.init(boxName);
  });

  setUp(() async {
    await LocalBox(boxName).erase();
  });

  test('restores a stored value when the persisted type matches', () async {
    final box = LocalBox(boxName);
    await box.write('event_sorting_type', 'popular');

    final setting = AppSetting<String>(
      key: 'event_sorting_type',
      box: box,
      defaultValue: 'latest',
    );

    expect(setting.value, 'popular');
  });

  test('keeps unrecognized data on disk when using a default', () async {
    final box = LocalBox(boxName);
    await box.write('include_device_events', 'true');

    final setting = AppSetting<bool>(
      key: 'include_device_events',
      box: box,
      defaultValue: true,
    );

    expect(setting.value, isTrue);
    expect(box.read('include_device_events'), 'true');
  });

  test('an unknown calendar preference cannot expose device events', () async {
    final box = LocalBox(AppSettingsService.storageBoxName);
    await box.write('include_device_events', 'future');
    final settings = AppSettingsService()..onInit();
    expect(settings.includeDeviceEvents.value, isFalse);
    expect(box.read('include_device_events'), 'future');
  });

  test('a service recreated immediately sees the latest setting', () {
    AppSetting<String> consent() => AppSetting(
      key: 'location_consent',
      box: LocalBox(boxName),
      defaultValue: '',
    );

    consent().value = 'v1 2026-12-21T08:30:00.000';
    expect(consent().value, 'v1 2026-12-21T08:30:00.000');
    consent().value = '';
    expect(consent().value, isEmpty);
  });
}
