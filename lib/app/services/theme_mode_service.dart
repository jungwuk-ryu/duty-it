import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Whether the app follows the system's light or dark look, or keeps the one
/// picked in settings. main() reads it before the first frame, so the app's
/// own screens open in the picked look; the native launch screen and system
/// sheets still follow the system.
class ThemeModeService extends GetxService {
  ThemeModeService(this._box, {ValueChanged<ThemeMode>? apply})
    : _apply = apply ?? Get.changeThemeMode,
      _mode =
          (ThemeMode.values.asNameMap()[_box.read(storageKey)] ??
                  ThemeMode.system)
              .obs;

  /// The service on the app settings box, which must already be initialized.
  factory ThemeModeService.stored() =>
      ThemeModeService(LocalBox(AppSettingsService.storageBoxName));

  /// A logout clears every service, so this puts it back from storage.
  static ThemeModeService ensureRegistered() =>
      Get.isRegistered<ThemeModeService>()
      ? Get.find<ThemeModeService>()
      : Get.put(ThemeModeService.stored(), permanent: true);

  static const storageKey = 'theme_mode';

  final LocalBox _box;
  final ValueChanged<ThemeMode> _apply;
  final Rx<ThemeMode> _mode;

  /// The picked look; [ThemeMode.system] until one is picked.
  ThemeMode get mode => _mode.value;

  /// Switches the running app to [value] and keeps it for the next launch.
  void select(ThemeMode value) {
    if (value == _mode.value) return;
    _mode.value = value;
    _apply(value);
    _box.write(storageKey, value.name);
  }
}
