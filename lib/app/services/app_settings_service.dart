import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/models/app_setting.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:get/get.dart';

class AppSettingsService extends GetxService {
  static const String storageBoxName = 'appSettings';

  late final LocalBox _box = LocalBox(storageBoxName);
  late final AppSetting<bool> includeDeviceEvents;

  /// The ids of the phone's calendars that stay out of the calendar here.
  late final AppSetting<List<dynamic>> hiddenDeviceCalendars;

  /// Those that are in it although the phone's own calendar leaves them out.
  late final AppSetting<List<dynamic>> shownDeviceCalendars;
  late final AppSetting<String> eventSortingType;
  late final AppSetting<String> jobSortingType;
  late final AppSetting<String> volunteerSortingType;

  /// Which list the events tab opened last: events or volunteering.
  late final AppSetting<String> homeFeed;

  /// The calendar shows only bookmarked events and postings, once signed in.
  late final AppSetting<bool> calendarBookmarkedOnly;

  /// Which dates the calendar marks: the days events run, when their
  /// applications open and close, and when job postings go up and close.
  late final AppSetting<bool> calendarEventDays;
  late final AppSetting<bool> calendarRecruitment;
  late final AppSetting<bool> calendarJobs;

  /// The same for the calendar under a roster, which is there for the duties:
  /// it marks none of these until it is asked to, and bookmarks first.
  late final AppSetting<bool> rosterBookmarkedOnly;
  late final AppSetting<bool> rosterEventDays;
  late final AppSetting<bool> rosterRecruitment;
  late final AppSetting<bool> rosterJobs;

  /// When the person agreed to the use of their location for nearby
  /// postings, as `v<terms version> <ISO time>`, or empty.
  late final AppSetting<String> locationConsent;

  /// How far nearby postings reach, in km; 0 for any distance. Only the
  /// choice is kept, never the place it was measured from.
  late final AppSetting<int> jobNearbyRadiusKm;

  /// Whether the job list has been told whom it is for, or not to ask.
  late final AppSetting<bool> jobCareerAnswered;

  @override
  void onInit() {
    super.onInit();
    // A new installation can use the normal default. A failed read must
    // not expose calendars the user may have chosen to hide.
    const deviceEventsKey = 'include_device_events';
    includeDeviceEvents = AppSetting(
      key: deviceEventsKey,
      box: _box,
      defaultValue: _box.isAvailable && !_box.keys.contains(deviceEventsKey),
    );
    hiddenDeviceCalendars = AppSetting(
      key: 'hidden_device_calendars',
      box: _box,
      defaultValue: const [],
    );
    shownDeviceCalendars = AppSetting(
      key: 'shown_device_calendars',
      box: _box,
      defaultValue: const [],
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
    volunteerSortingType = AppSetting(
      key: 'volunteer_sorting_type',
      box: _box,
      defaultValue: 'deadline',
    );
    // A 1.6 volunteer-only list moved to its own tab. Keep the original
    // filter intact, and always honor a tab chosen after the upgrade.
    final volunteerOnly =
        _box.isAvailable &&
        !_box.keys.contains('home_feed') &&
        Get.isRegistered<SearchFilterService>() &&
        Get.find<SearchFilterService>().hadOnlyVolunteering;
    homeFeed = AppSetting(
      key: 'home_feed',
      box: _box,
      defaultValue: volunteerOnly ? 'volunteer' : 'event',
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
    rosterBookmarkedOnly = AppSetting(
      key: 'roster_bookmarked_only',
      box: _box,
      defaultValue: true,
    );
    rosterEventDays = AppSetting(
      key: 'roster_event_days',
      box: _box,
      defaultValue: false,
    );
    rosterRecruitment = AppSetting(
      key: 'roster_recruitment',
      box: _box,
      defaultValue: false,
    );
    rosterJobs = AppSetting(key: 'roster_jobs', box: _box, defaultValue: false);
    locationConsent = AppSetting(
      key: 'location_consent',
      box: _box,
      defaultValue: '',
    );
    jobNearbyRadiusKm = AppSetting(
      key: 'job_nearby_radius_km',
      box: _box,
      defaultValue: 0,
    );
    jobCareerAnswered = AppSetting(
      key: 'job_career_answered',
      box: _box,
      defaultValue: false,
    );
  }
}
