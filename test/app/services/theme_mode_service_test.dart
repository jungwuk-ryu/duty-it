import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/theme_mode_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalBox box;
  late List<ThemeMode> applied;

  setUpAll(() => LocalBox.init(AppSettingsService.storageBoxName));

  setUp(() async {
    Get.reset();
    Get.testMode = true;
    box = LocalBox(AppSettingsService.storageBoxName);
    await box.erase();
    applied = [];
  });

  tearDown(Get.reset);

  ThemeModeService service() => ThemeModeService(box, apply: applied.add);

  test('follows the system until a theme is picked', () {
    expect(service().mode, ThemeMode.system);
  });

  test('reads the picked theme back on the next launch', () async {
    service().select(ThemeMode.dark);
    expect(applied, [ThemeMode.dark]);
    expect(box.read(ThemeModeService.storageKey), 'dark');

    expect(service().mode, ThemeMode.dark);
  });

  test('falls back to the system for a value it cannot read', () async {
    for (final stored in ['sepia', 1, true]) {
      await box.write(ThemeModeService.storageKey, stored);
      expect(service().mode, ThemeMode.system, reason: '$stored');
    }
  });

  test('picking the current theme again changes nothing', () async {
    await box.write(ThemeModeService.storageKey, 'light');
    final themes = service();
    themes.select(ThemeMode.light);
    expect(applied, isEmpty);

    themes.select(ThemeMode.system);
    expect(themes.mode, ThemeMode.system);
    expect(applied, [ThemeMode.system]);
    expect(box.read(ThemeModeService.storageKey), 'system');
  });

  test('the theme comes back after a logout clears services', () async {
    Get.put(service(), permanent: true).select(ThemeMode.dark);

    // What AppUtils.resetApp does on logout and account deletion.
    await Get.deleteAll(force: true);
    expect(Get.isRegistered<ThemeModeService>(), isFalse);

    // Settings find it again, holding what was picked.
    expect(ThemeModeService.ensureRegistered().mode, ThemeMode.dark);
    expect(Get.isRegistered<ThemeModeService>(), isTrue);
  });
}
