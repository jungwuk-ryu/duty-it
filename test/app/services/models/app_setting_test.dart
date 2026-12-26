
import 'package:duty_it/app/core/storage/local_box.dart';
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

  test('falls back to default when the persisted type does not match', () async {
    final box = LocalBox(boxName);
    await box.write('include_device_events', 'true');

    final setting = AppSetting<bool>(
      key: 'include_device_events',
      box: box,
      defaultValue: true,
    );

    expect(setting.value, isTrue);
    expect(box.read('include_device_events'), isNull);
  });
}
