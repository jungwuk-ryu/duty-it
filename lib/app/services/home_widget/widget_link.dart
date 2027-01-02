import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_sorting_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/utils/event_deep_link.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';

/// Where a tap on a home-screen widget leads.
///
/// Any app or web page can open a `dutyit://` link, so only positive ids,
/// real dates and known codes are taken; a link with anything else just
/// brings the app forward.
sealed class WidgetLink {
  const WidgetLink();

  static WidgetLink? parse(Uri uri) {
    try {
      return _parse(uri);
    } on FormatException {
      return null; // Not UTF-8 once its percent signs are decoded.
    } on ArgumentError {
      return null;
    }
  }

  static WidgetLink? _parse(Uri uri) {
    if (uri.scheme != 'dutyit' || uri.userInfo.isNotEmpty || uri.hasPort) {
      return null;
    }
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    switch (uri.host) {
      case 'events':
        final id = eventIdFromDeepLink(uri);
        return id == null ? null : WidgetEventLink(id);
      case 'jobs' when segments.length == 1:
        final id = positiveLinkId(segments.single);
        return id == null ? null : WidgetJobLink(id);
      case 'jobs' when segments.isEmpty:
        return _jobList(uri);
      case 'calendar' when segments.isEmpty:
        return _calendar(uri);
      case 'duty' when segments.isEmpty:
        return _duty(uri);
      case 'together' when segments.isEmpty:
        return const WidgetTogetherLink();
      case 'd-day' when segments.isEmpty:
        return const WidgetDDayLink();
      case 'bookmarks' when segments.isEmpty:
        return const WidgetBookmarksLink();
      case 'wake' when segments.length == 1 && segments.single == 'alarms':
        return const WidgetWakeLink();
    }
    return null;
  }

  static WidgetLink? _jobList(Uri uri) {
    final regions = _codes(uri, 'region', _region);
    final facilities = _codes(uri, 'facility', FacilityType.fromCode);
    final sort = switch (uri.queryParameters['sort']) {
      null || 'latest' => JobSortingType.latest,
      'closing' => JobSortingType.closingSoon,
      _ => null,
    };
    if (regions == null || facilities == null || sort == null) return null;
    return WidgetJobListLink(
      regions: regions,
      facilities: facilities,
      sort: sort,
    );
  }

  static WidgetLink? _calendar(Uri uri) {
    final date = uri.queryParameters['date'];
    final day = date == null ? null : _day(date);
    final bookmarks = switch (uri.queryParameters['bookmarks']) {
      '1' => true,
      '0' => false,
      _ => null,
    };
    if ((date != null && day == null) || bookmarks == null) return null;
    return WidgetCalendarLink(day: day, bookmarksOnly: bookmarks);
  }

  static WidgetLink? _duty(Uri uri) {
    final date = uri.queryParameters['date'];
    final day = date == null ? null : _day(date);
    final adds = switch (uri.queryParameters['add']) {
      null => false,
      '1' => true,
      _ => null,
    };
    if ((date != null && day == null) || adds == null) return null;
    return WidgetDutyLink(day: day, adds: adds);
  }

  /// The comma-separated codes of [name]; empty without it, null if one is
  /// unknown.
  static Set<T>? _codes<T extends Object>(
    Uri uri,
    String name,
    T? Function(String code) read,
  ) {
    final value = uri.queryParameters[name] ?? '';
    if (value.isEmpty) return <T>{};
    final result = <T>{};
    for (final code in value.split(',')) {
      final known = read(code);
      if (known == null) return null;
      result.add(known);
    }
    return result;
  }

  static WorkRegion? _region(String code) {
    for (final region in supportedJobFilterWorkRegions) {
      if (region.name.toUpperCase() == code) return region;
    }
    return null;
  }

  static DateTime? _day(String text) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) return null;
    final day = DateTime.tryParse('${text}T00:00:00Z');
    // DateTime rolls 02-30 over to March rather than refusing it.
    return day != null && day.toIso8601String().startsWith(text) ? day : null;
  }

  static final _source = RegExp(
    r'^(?:(?:schedule|new_jobs)_(?:small|medium|lock)|'
    r'duty_(?:small|medium|large|lock|week|notice)|'
    r'(?:together|d_day)_(?:small|lock))$',
  );

  /// Which widget, at which size, opened the app: `schedule_small`.
  static String? source(Uri uri) {
    if (uri.scheme != 'dutyit' || parse(uri) == null) return null;
    try {
      final from = uri.queryParameters['from'];
      return from != null && _source.hasMatch(from) ? from : null;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }
}

final class WidgetEventLink extends WidgetLink {
  const WidgetEventLink(this.eventId);
  final int eventId;
}

final class WidgetJobLink extends WidgetLink {
  const WidgetJobLink(this.jobPostingId);
  final int jobPostingId;
}

/// The job list under the widget's own conditions.
final class WidgetJobListLink extends WidgetLink {
  const WidgetJobListLink({
    required this.regions,
    required this.facilities,
    required this.sort,
  });
  final Set<WorkRegion> regions;
  final Set<FacilityType> facilities;
  final JobSortingType sort;
}

/// The calendar, with bookmarks only or with everything.
final class WidgetCalendarLink extends WidgetLink {
  const WidgetCalendarLink({required this.day, required this.bookmarksOnly});

  /// The day to select, at UTC midnight; today without one.
  final DateTime? day;
  final bool bookmarksOnly;
}

/// The roster, on [day] or on the next duty.
final class WidgetDutyLink extends WidgetLink {
  const WidgetDutyLink({required this.day, required this.adds});

  /// At UTC midnight.
  final DateTime? day;

  /// To put duties in where there are none yet, from [day] on.
  final bool adds;
}

/// The day that is counted down to, or the way to have one.
final class WidgetDDayLink extends WidgetLink {
  const WidgetDDayLink();
}

/// The friends I have days off with.
final class WidgetTogetherLink extends WidgetLink {
  const WidgetTogetherLink();
}

/// The bookmarked postings, to see whether those without a deadline are
/// still open.
final class WidgetBookmarksLink extends WidgetLink {
  const WidgetBookmarksLink();
}

/// The phone looked over for its alarms. A notice of the phone itself leads
/// here: see `WakeNotices.kt`.
final class WidgetWakeLink extends WidgetLink {
  const WidgetWakeLink();
}
