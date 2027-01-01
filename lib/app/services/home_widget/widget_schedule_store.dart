import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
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
  // Rows only show a short title. Reject oversized input before running
  // title cleanup on it or putting it in the file read by the launcher.
  static const _maxLabelLength = 1024;

  final HomeWidgetPlatform platform;
  final LocalBox box;
  final DateTime Function() _now;
  static final _lock = Lock();

  /// The account whose bookmarks the widget has; null if it has none.
  String? get owner {
    final value = box.read<String>(_ownerKey);
    return value != null && value.isNotEmpty ? value : null;
  }

  bool needsClear(String? uid) =>
      box.hasData(_ownerKey) && (owner == null || owner != uid);

  bool isOlderThan(Duration age) {
    final savedAt = DateTime.tryParse(box.read<String>(_savedAtKey) ?? '');
    if (savedAt == null) return true;
    final passed = _now().difference(savedAt);
    return passed.isNegative || passed >= age;
  }

  /// The signed-in account's bookmarks, or null if they could not be loaded.
  Future<WidgetSchedule?> load(ApiClient api) async {
    final eventsRequest = api.getEvents(bookmarked: true, size: _pageSize);
    final jobsRequest = api.getJobPostings(
      bookmarked: true,
      size: _pageSize,
      field: JobSortingType.closingSoon.field,
      workRegions: const [],
      employmentTypes: const [],
    );
    final (events, jobs) = await (eventsRequest, jobsRequest).wait;
    if (events is! RequestSuccess<EventsResponse> ||
        jobs is! RequestSuccess<JobPostingsResponse> ||
        events.guestFallback ||
        jobs.guestFallback ||
        events.data.events.length > _pageSize ||
        jobs.data.jobs.length > _pageSize ||
        events.data.events.any(
          (event) =>
              event.title.length > _maxLabelLength ||
              event.host.name.length > _maxLabelLength,
        ) ||
        jobs.data.jobs.any(
          (job) =>
              job.title.length > _maxLabelLength ||
              job.companyName.length > _maxLabelLength,
        )) {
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
    );
    if (finished is! RequestSuccess<EventsResponse> || finished.guestFallback) {
      return null;
    }
    return WidgetSchedule.of(
      const [],
      now: _now(),
      hasPast: finished.data.events.isNotEmpty,
    );
  }

  /// Hands [schedule] over, unless [isCurrent] says the account has changed
  /// since it was loaded.
  Future<bool> save(
    WidgetSchedule schedule, {
    required String? owner,
    bool Function()? isCurrent,
  }) => _lock.synchronized(() async {
    if (isCurrent?.call() == false) return false;
    // The private file and the launcher's copy cannot be committed together.
    // Mark a change of owner before publishing. After an interruption neither
    // account may assume the widget still belongs to it.
    if (owner != null && this.owner != owner) {
      try {
        await box.write(_ownerKey, '');
      } catch (_) {
        return false;
      }
      if (isCurrent?.call() == false) return false;
    }
    if (!await platform.saveSchedule(schedule.toJson())) return false;
    final current = isCurrent?.call() != false;
    if (!current && owner != null) {
      if (!await platform.saveSchedule(
        WidgetSchedule.signedOut(now: _now()).toJson(),
      )) {
        return false;
      }
    }
    try {
      await Future.wait([
        if (!current || owner == null)
          box.remove(_ownerKey)
        else
          box.write(_ownerKey, owner),
        box.write(_savedAtKey, schedule.savedAt.toUtc().toIso8601String()),
      ]);
    } catch (_) {
      // In particular, clearing the native copy must still work on a full
      // disk. Stale metadata will make the next launch retry the handover.
      return false;
    }
    return current;
  });

  /// Leaves the widget no one's bookmarks.
  Future<void> clear() =>
      save(WidgetSchedule.signedOut(now: _now()), owner: null);
}
