import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/web_page.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_consent_sheet.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:duty_it/app/services/theme_mode_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:synchronized/synchronized.dart';
import 'package:url_launcher/url_launcher_string.dart';

class SettingsViewController extends GetxController {
  static const contactEmail = 'contact@dutyit.net';
  static const privacyPolicyUrl = 'https://www.dutyit.net/privacy';

  RxBool hasPermission = RxBool(false);

  /// The installed version, empty until read or if the platform can't say.
  final RxString appVersion = ''.obs;
  final Lock _settingUpdateLock = Lock();
  ApiClient get api => Get.find<ApiClient>();
  AppSettingsService get appSettingsService => Get.find<AppSettingsService>();
  AuthService get authService => Get.find<AuthService>();

  // The account getters read the observable profile before the sign-in check,
  // so an Obx built on them always subscribes, even for a guest.

  bool get isSignedIn =>
      authService.appUser != null || authService.isLoggined();
  bool get canManageNotifications => isSignedIn;

  /// The member's nickname; null for guests, while the profile loads, and
  /// for the API's "?" placeholder.
  String? get accountName {
    final name = authService.appUser?.nickname.trim();
    if (!isSignedIn || name == null || name.isEmpty || name == '?') return null;
    return name;
  }

  /// The member's address, or null when the profile has none on record.
  String? get accountEmail {
    final email = authService.appUser?.email;
    return isSignedIn && email != null && email.contains('@') ? email : null;
  }

  /// Whether this system can have the app's home-screen widgets.
  bool get hasHomeWidgets => HomeWidgetService.current?.isAvailable ?? false;

  void openHomeWidgetSettings() => Get.toNamed(Routes.HOME_WIDGETS);

  ThemeModeService get _themeModeService => ThemeModeService.ensureRegistered();

  /// The app's look: the system's, or always light or dark.
  ThemeMode get themeMode => _themeModeService.mode;

  void selectThemeMode(ThemeMode mode) {
    if (mode == themeMode) return;
    HapticFeedback.selectionClick();
    _themeModeService.select(mode);
  }

  NearbyLocationService? get _nearby =>
      Get.isRegistered<NearbyLocationService>()
      ? Get.find<NearbyLocationService>()
      : null;

  /// Whether the app has nearby postings, and so their consent and terms.
  bool get offersNearby => _nearby != null;

  /// Whether the job list can use the phone's place for nearby postings.
  /// An Obx built on it follows a change to the stored consent.
  bool get locationConsented => _nearby?.hasConsent ?? false;

  /// Agrees to, or withdraws, the use of location for nearby postings.
  Future<void> toggleLocationConsent() async {
    final nearby = _nearby;
    if (nearby == null) return;
    if (!nearby.hasConsent) {
      if (!await NearbyConsentSheet.show(showsList: false)) return;
      nearby.giveConsent();
      AppUtils.showSnackBar('채용 탭의 ‘내 주변’에서 가까운 공고를 볼 수 있어요');
      return;
    }
    final withdraw = await showDialog<bool>(
      context: Get.context!,
      builder: (dialogContext) => AlertDialog(
        title: const Text('위치 정보 이용 동의를 철회할까요?'),
        content: const Text('내 주변 공고가 꺼지고, 다시 보려면 새로 동의해야 해요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('철회'),
          ),
        ],
      ),
    );
    if (withdraw != true) return;
    nearby.withdrawConsent();
    AppUtils.showSnackBar('위치 정보 이용 동의를 철회했어요');
  }

  Future<void> openLocationTerms() => NearbyConsentSheet.openTerms();

  // 북마크 알림
  bool get bookmarkNoti => settings?.bookmark ?? false;

  // 캘린더 알림
  bool get calendarNoti => settings?.calendar ?? false;

  // System permission can change independently of the choice saved in
  // DuIt, e.g. when restoring app data on a new phone.
  final _calendarAccess = true.obs;
  bool _requestingCalendar = false;
  int _calendarRevision = 0;
  bool get includeDeviceEvents =>
      appSettingsService.includeDeviceEvents.value && _calendarAccess.value;

  // 마케팅 알림
  bool get marketingNoti => settings?.marketing ?? false;

  // 푸시 알림
  bool get pushNoti => hasPermission.value ? (settings?.push ?? false) : false;

  AlarmSettings? get settings => authService.appUser?.alarmSettings;

  @override
  void onInit() {
    super.onInit();
    _initialize();
    _loadAppVersion();
  }

  /// Account settings for members; sign-in for guests.
  void openAccount() {
    HapticFeedback.selectionClick();
    Get.toNamed(isSignedIn ? Routes.ACCOUNT : Routes.LOGIN);
  }

  /// Opens the mail app, or copies the address when no app can send mail.
  Future<void> contactByEmail() async {
    if (await _launch('mailto:$contactEmail')) return;
    try {
      await Clipboard.setData(const ClipboardData(text: contactEmail));
      AppUtils.showSnackBar('메일 앱을 열 수 없어 주소를 복사했어요');
    } on PlatformException {
      AppUtils.showSnackBar('$contactEmail 으로 문의해 주세요');
    }
  }

  Future<void> openPrivacyPolicy() => WebPage.open(privacyPolicyUrl);

  Future toggleBookmarkNoti() async {
    HapticFeedback.mediumImpact();
    final user = await _ensureAppUserLoaded();
    if (user == null) return;

    await _settingUpdateLock.synchronized(() async {
      await api.updateUserSettings(
        user.alarmSettings.copyWith(bookmark: !user.alarmSettings.bookmark),
      );
    });
  }

  Future toggleCalendarNoti() async {
    HapticFeedback.mediumImpact();
    final user = await _ensureAppUserLoaded();
    if (user == null) return;

    await _settingUpdateLock.synchronized(() async {
      await api.updateUserSettings(
        user.alarmSettings.copyWith(calendar: !user.alarmSettings.calendar),
      );
    });
  }

  Future toggleMarketingNoti() async {
    HapticFeedback.mediumImpact();
    final user = await _ensureAppUserLoaded();
    if (user == null) return;

    await _settingUpdateLock.synchronized(() async {
      await api.updateUserSettings(
        user.alarmSettings.copyWith(marketing: !user.alarmSettings.marketing),
      );
    });
  }

  Future<void> openNotificationSettings() async {
    if (!canManageNotifications) return;

    HapticFeedback.mediumImpact();
    await Get.toNamed(Routes.NOTIFICATION_SETTINGS);
    await _initialize();
  }

  Future<void> toggleIncludeDeviceEvents() async {
    if (isClosed || _requestingCalendar) return;
    HapticFeedback.mediumImpact();
    _calendarRevision++;
    final setting = appSettingsService.includeDeviceEvents;
    if (includeDeviceEvents) {
      setting.value = false;
      return;
    }

    _requestingCalendar = true;
    try {
      final allowed = await Get.find<CalendarService>().requestPermission();
      if (isClosed ||
          !identical(setting, appSettingsService.includeDeviceEvents)) {
        return;
      }
      _calendarAccess.value = allowed;
      if (!allowed) {
        await openAppSettings();
        return;
      }
      if (setting.value) {
        // Calendar access was restored without a change of preference.
        setting.rxValue.refresh();
      } else {
        setting.value = true;
      }
    } catch (_) {
      if (!isClosed) AppUtils.showSnackBar('캘린더 권한을 확인하지 못했어요');
    } finally {
      _requestingCalendar = false;
    }
  }

  Future togglePushNoti() async {
    HapticFeedback.mediumImpact();

    if (!hasPermission.value) {
      var status = await Permission.notification.request();
      await _updatePermissionStatus();

      if (status.isPermanentlyDenied || status.isRestricted) {
        await openAppSettings();
      }

      if (settings?.push ?? true) return;
    }

    if (!hasPermission.value) return;
    final user = await _ensureAppUserLoaded();
    if (user == null) return;

    await _settingUpdateLock.synchronized(() async {
      await api.updateUserSettings(
        user.alarmSettings.copyWith(push: !user.alarmSettings.push),
      );
    });
  }

  Future<void> _initialize() async {
    if (canManageNotifications) {
      await _updatePermissionStatus();
      await _ensureAppUserLoaded();
    }

    if (isClosed || !appSettingsService.includeDeviceEvents.value) return;
    final revision = ++_calendarRevision;
    try {
      final allowed = await Get.find<CalendarService>()
          .checkPermission()
          .timeout(const Duration(seconds: 5));
      if (!isClosed && revision == _calendarRevision) {
        _calendarAccess.value = allowed;
      }
    } catch (_) {
      // Opening settings must never turn a plugin failure into a saved opt-out.
    }
  }

  /// Whether a handler took [url]; a missing app throws on some platforms.
  Future<bool> _launch(String url) async {
    try {
      return await launchUrlString(url);
    } on PlatformException {
      return false;
    }
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!isClosed) appVersion.value = info.version;
    } catch (_) {
      // The footer leaves the version out rather than failing the page.
    }
  }

  Future _updatePermissionStatus() async {
    final status = await Permission.notification.status;
    hasPermission.value = status.isGranted || status.isProvisional;
  }

  Future<AppUser?> _ensureAppUserLoaded() async {
    return authService.ensureAppUserLoaded();
  }
}
