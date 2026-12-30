import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/models/app_setting.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// Whether the phone's own calendar shows beside Duit's dates, wherever that
/// can be turned on or off. System permission can change independently of the
/// choice saved here, such as when app data is restored on a new phone.
class DeviceCalendarSwitch {
  AppSettingsService get _settings => Get.find<AppSettingsService>();

  /// Null until the system has said whether we may look.
  final _access = Rxn<bool>();
  bool _requesting = false;
  bool _closed = false;
  int _revision = 0;

  /// Counts as on until something else is known.
  bool get isOn =>
      _settings.includeDeviceEvents.value && (_access.value ?? true);

  bool get isKnown =>
      !_settings.includeDeviceEvents.value || _access.value != null;

  /// Nobody turned it off, and yet it does not show: the system was never
  /// asked, or said no.
  bool get isMissing =>
      !kIsWeb && _settings.includeDeviceEvents.value && _access.value == false;

  /// Whether what is in the calendar [id] shows, where the phone's do at all.
  /// One that [isHidden] in the phone's own calendar only does if somebody
  /// wants it to.
  bool shows(String id, {bool isHidden = false}) =>
      !_settings.hiddenDeviceCalendars.value.contains(id) &&
      (!isHidden || _settings.shownDeviceCalendars.value.contains(id));

  void toggleCalendar(String id, {bool isHidden = false}) {
    final shows = this.shows(id, isHidden: isHidden);
    void put(AppSetting<List<dynamic>> setting, {required bool isIn}) {
      if (setting.value.contains(id) == isIn) return;
      setting.value = [
        for (final other in setting.value)
          if (other != id) other,
        if (isIn) id,
      ];
    }

    put(_settings.shownDeviceCalendars, isIn: !shows && isHidden);
    put(_settings.hiddenDeviceCalendars, isIn: shows);
  }

  /// Says whether it came to an answer, whichever that was.
  Future<bool> toggle() async {
    if (_closed || _requesting) return false;
    _revision++;
    final setting = _settings.includeDeviceEvents;
    if (isOn) {
      setting.value = false;
      return true;
    }

    _requesting = true;
    try {
      final calendars = Get.find<CalendarService>();
      final wasRefused = await calendars.isRefusedForGood();
      final allowed = await calendars.requestPermission();
      // Another account may have signed in while the system was asking.
      if (_closed || !identical(setting, _settings.includeDeviceEvents)) {
        return false;
      }
      _access.value = allowed;
      if (!allowed) {
        // Whoever has just said no is not sent there to say it again.
        if (wasRefused && await calendars.isRefusedForGood()) {
          await openAppSettings();
        }
        return true;
      }
      if (setting.value) {
        // Calendar access was restored without a change of preference.
        setting.rxValue.refresh();
      } else {
        setting.value = true;
      }
      return true;
    } catch (_) {
      if (!_closed) AppUtils.showSnackBar('캘린더 권한을 확인하지 못했어요');
      return false;
    } finally {
      _requesting = false;
    }
  }

  /// Looks whether the system still lets us read the calendar.
  Future<void> checkAccess() async {
    if (_closed || !_settings.includeDeviceEvents.value) return;
    final revision = ++_revision;
    try {
      final allowed = await Get.find<CalendarService>()
          .checkPermission()
          .timeout(const Duration(seconds: 5));
      if (!_closed && revision == _revision) _access.value = allowed;
    } catch (_) {
      // Looking must never turn a plugin failure into a saved opt-out.
    }
  }

  void close() => _closed = true;
}
