import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/models/app_setting.dart';
import 'package:get/get.dart';

/// A setting kept in memory alone, so that nothing a test changes is stored
/// for the next one.
class FakeSetting<T> implements AppSetting<T> {
  FakeSetting(T value) : rxValue = Rx<T>(value);

  @override
  final Rx<T> rxValue;

  @override
  T get value => rxValue.value;

  @override
  set value(T value) => rxValue.value = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The app's settings at their defaults, in memory alone.
class FakeAppSettings extends GetxService implements AppSettingsService {
  @override
  final includeDeviceEvents = FakeSetting(true);
  @override
  final hiddenDeviceCalendars = FakeSetting<List<dynamic>>(const []);
  @override
  final shownDeviceCalendars = FakeSetting<List<dynamic>>(const []);
  @override
  final calendarBookmarkedOnly = FakeSetting(true);
  @override
  final calendarEventDays = FakeSetting(true);
  @override
  final calendarRecruitment = FakeSetting(true);
  @override
  final calendarJobs = FakeSetting(true);
  @override
  final rosterBookmarkedOnly = FakeSetting(true);
  @override
  final rosterEventDays = FakeSetting(false);
  @override
  final rosterRecruitment = FakeSetting(false);
  @override
  final rosterJobs = FakeSetting(false);
  @override
  final eventSortingType = FakeSetting('latest');
  @override
  final jobSortingType = FakeSetting('latest');
  @override
  final volunteerSortingType = FakeSetting('deadline');
  @override
  final homeFeed = FakeSetting('event');
  @override
  final locationConsent = FakeSetting('');
  @override
  final jobNearbyRadiusKm = FakeSetting(0);
  @override
  final jobCareerAnswered = FakeSetting(false);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
