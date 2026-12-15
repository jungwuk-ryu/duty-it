import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:get_storage/get_storage.dart';
import 'package:synchronized/synchronized.dart';

/// Keeps the schedule widget's bookmarks: loads them, hands them over, and
/// remembers whose they are and how old. The app and the job that runs
/// without it share this.
class WidgetScheduleStore {
  WidgetScheduleStore({
    required this.platform,
    required this.box,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const _ownerKey = 'scheduleOwner';
  static const _savedAtKey = 'scheduleSavedAt';
  static const _pageSize = 100;

  final HomeWidgetPlatform platform;
  final GetStorage box;
  final DateTime Function() _now;
  final _lock = Lock();

  /// The account whose bookmarks the widget has; null if it has none.
  String? get owner => box.read<String>(_ownerKey);

  bool isOlderThan(Duration age) {
    final savedAt = DateTime.tryParse(box.read<String>(_savedAtKey) ?? '');
    if (savedAt == null) return true;
    final passed = _now().difference(savedAt);
    return passed.isNegative || passed >= age;
  }

  /// The signed-in account's bookmarks, or null if they could not be loaded.
  Future<WidgetSchedule?> load(ApiClient api) async {
    final eventsRequest = api.getEvents(
      bookmarked: true,
      size: _pageSize,
      types: const [],
    );
    final jobsRequest = api.getJobPostings(
      bookmarked: true,
      size: _pageSize,
      field: JobSortingType.closingSoon.field,
      workRegions: const [],
      employmentTypes: const [],
    );
    final events = await eventsRequest;
    final jobs = await jobsRequest;
    if (events is! RequestSuccess<EventsResponse> ||
        jobs is! RequestSuccess<JobPostingsResponse>) {
      return null;
    }
    final open = [
      for (final job in jobs.data.jobs)
        if (!job.isClosed) job,
    ];
    final schedule = WidgetSchedule.of(
      [
        for (final event in events.data.events)
          WidgetScheduleItem.fromEvent(event),
        for (final job in open) WidgetScheduleItem.fromJob(job),
      ],
      now: _now(),
      hasPast: open.length < jobs.data.jobs.length,
    );
    if (schedule.items.isNotEmpty || schedule.hasPast) return schedule;

    // Only past events, or no bookmark at all?
    final finished = await api.getEvents(
      bookmarked: true,
      finished: true,
      size: 1,
      types: const [],
    );
    return WidgetSchedule.of(
      const [],
      now: _now(),
      hasPast:
          finished is RequestSuccess<EventsResponse> &&
          finished.data.events.isNotEmpty,
    );
  }

  /// Hands [schedule] over, unless [isCurrent] says the account has changed
  /// since it was loaded. Where that fails, the widget still has what it had,
  /// and whose it is stays noted, so that it is tried again.
  Future<bool> save(
    WidgetSchedule schedule, {
    required String? owner,
    bool Function()? isCurrent,
  }) => _lock.synchronized(() async {
    if (isCurrent?.call() == false) return false;
    if (!await platform.saveSchedule(schedule.toJson())) return false;
    if (owner == null) {
      await box.remove(_ownerKey);
    } else {
      await box.write(_ownerKey, owner);
    }
    await box.write(_savedAtKey, schedule.savedAt.toUtc().toIso8601String());
    return true;
  });

  /// Leaves the widget no one's bookmarks.
  Future<void> clear() =>
      save(WidgetSchedule.signedOut(now: _now()), owner: null);
}
