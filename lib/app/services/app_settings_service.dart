import 'package:duty_it/app/services/models/app_setting.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

class AppSettingsService extends GetxService {
  static const String storageBoxName = 'appSettings';

  late final GetStorage _box = GetStorage(storageBoxName);
  late final AppSetting<bool> includeDeviceEvents;
  late final AppSetting<String> eventSortingType;
  late final AppSetting<String> jobSortingType;

  /// The calendar shows only bookmarked events and postings, once signed in.
  late final AppSetting<bool> calendarBookmarkedOnly;

  /// Which dates the calendar marks: the days events run, when their
  /// applications open and close, and when job postings go up and close.
  late final AppSetting<bool> calendarEventDays;
  late final AppSetting<bool> calendarRecruitment;
  late final AppSetting<bool> calendarJobs;

  @override
  void onInit() async {
    super.onInit();
    includeDeviceEvents = AppSetting(
      key: 'include_device_events',
      box: _box,
      defaultValue: true,
    );
    eventSortingType = AppSetting(
      key: 'event_sorting_type',
      box: _box,
      defaultValue: 'latest',
    );
    jobSortingType = AppSetting(
      key: 'job_sorting_type',
      box: _box,
      defaultValue: 'latest',
    );
    calendarBookmarkedOnly = AppSetting(
      key: 'calendar_bookmarked_only',
      box: _box,
      defaultValue: true,
    );
    calendarEventDays = AppSetting(
      key: 'calendar_event_days',
      box: _box,
      defaultValue: true,
    );
    calendarRecruitment = AppSetting(
      key: 'calendar_recruitment',
      box: _box,
      defaultValue: true,
    );
    calendarJobs = AppSetting(
      key: 'calendar_jobs',
      box: _box,
      defaultValue: true,
    );
  }
}
