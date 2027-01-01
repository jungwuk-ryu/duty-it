import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';

/// What happens on a date the schedule widget counts down to.
enum WidgetDateKind {
  /// Applications open.
  opens,

  /// Applications close.
  closes,

  /// The event itself.
  starts,
}

/// One date of a bookmark, in Korean wall time flagged as UTC, as
/// [EventTime.seoulWallTime] gives it.
class WidgetDate {
  WidgetDate(this.kind, this.at, {this.until});

  final WidgetDateKind kind;
  final DateTime at;

  /// When an event that runs from [at] is over.
  final DateTime? until;

  /// Midnight, or the minute before it, stands for the whole day: that is
  /// how dates without a time arrive.
  static bool isWholeDay(DateTime time) =>
      (time.hour == 0 && time.minute == 0) ||
      (time.hour == 23 && time.minute == 59);

  static DateTime _nextMidnight(DateTime time) =>
      DateTime.utc(time.year, time.month, time.day + 1);

  static DateTime _passes(DateTime time) =>
      isWholeDay(time) ? _nextMidnight(time) : time;

  /// When this date is behind us.
  DateTime get passesAt => _passes(at);

  /// When an event is over: at the end of its day if it names no end.
  DateTime get endsAt {
    final until = this.until;
    return until == null || until.isBefore(at)
        ? _nextMidnight(at)
        : _passes(until);
  }

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'at': _wallTime(at),
    if (until != null) 'until': _wallTime(until!),
  };

  static String _wallTime(DateTime time) =>
      time.toIso8601String().substring(0, 16);
}

/// The date of a bookmark to show now.
class WidgetNextDate {
  const WidgetNextDate(this.date, this.daysLeft, {this.isOngoing = false});

  final WidgetDate date;
  final int daysLeft;

  /// The event has started and is not over.
  final bool isOngoing;

  /// The time the widget names: when an event under way ends, else [date].
  DateTime get _named {
    if (!isOngoing) return date.at;
    final until = date.until;
    return until == null || until.isBefore(date.at)
        ? DateTime.utc(date.at.year, date.at.month, date.at.day)
        : until;
  }

  /// "12.18 금".
  String get dayText {
    final day = _named;
    return '${day.month}.${day.day} ${AppUtils.weekDay2Text(day.weekday)}';
  }

  /// "18:00", or nothing for a date that stands for the whole day.
  String get timeText {
    final time = _named;
    if (WidgetDate.isWholeDay(time)) return '';
    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }
}

/// Tells one bookmark from another: events and postings are counted apart.
typedef BookmarkedItem = ({bool isEvent, int id});

/// A bookmarked event or posting as the schedule widget keeps it.
class WidgetScheduleItem {
  const WidgetScheduleItem({
    required this.isEvent,
    required this.id,
    required this.title,
    required this.dates,
    this.event,
    this.job,
  });

  factory WidgetScheduleItem.fromEvent(Event event) => WidgetScheduleItem(
    isEvent: true,
    id: event.id,
    event: event,
    title: WidgetText.eventTitle(event.title, event.host.name),
    dates: [
      if (event.recruitmentStartAt case final at?)
        WidgetDate(WidgetDateKind.opens, at.seoulWallTime),
      if (event.recruitmentEndAt case final at?)
        WidgetDate(WidgetDateKind.closes, at.seoulWallTime),
      if (event.startAt case final at?)
        WidgetDate(
          WidgetDateKind.starts,
          at.seoulWallTime,
          until: event.endAt?.seoulWallTime,
        ),
    ],
  );

  factory WidgetScheduleItem.fromJob(JobPosting job) => WidgetScheduleItem(
    isEvent: false,
    id: job.id,
    job: job,
    title: WidgetText.jobTitle(job.title, job.companyName),
    dates: [
      if (job.deadline case final at?)
        WidgetDate(WidgetDateKind.closes, at.seoulWallTime),
    ],
  );

  final bool isEvent;
  final int id;
  final String title;

  /// Empty for a posting open until it hires.
  final List<WidgetDate> dates;

  /// What it was made from, for the app itself to show and open.
  final Event? event;
  final JobPosting? job;

  /// The next of its dates, else the event under way; null once all passed.
  WidgetNextDate? next(DateTime now) {
    final wallNow = now.toUtc().seoulWallTime;
    WidgetDate? upcoming;
    for (final date in dates) {
      if (!wallNow.isBefore(date.passesAt)) continue;
      if (upcoming == null || date.passesAt.isBefore(upcoming.passesAt)) {
        upcoming = date;
      }
    }
    if (upcoming != null) {
      return WidgetNextDate(upcoming, _daysBetween(wallNow, upcoming.at));
    }
    for (final date in dates) {
      if (date.kind == WidgetDateKind.starts && wallNow.isBefore(date.endsAt)) {
        return WidgetNextDate(
          date,
          _daysBetween(wallNow, date.at),
          isOngoing: true,
        );
      }
    }
    return null;
  }

  /// When applications close, unless nobody says or it is too late.
  WidgetNextDate? closing(DateTime now) {
    final wallNow = now.toUtc().seoulWallTime;
    for (final date in dates) {
      if (date.kind == WidgetDateKind.closes &&
          wallNow.isBefore(date.passesAt)) {
        return WidgetNextDate(date, _daysBetween(wallNow, date.at));
      }
    }
    return null;
  }

  static int _daysBetween(DateTime from, DateTime to) =>
      AppUtils.calendarDay(to).difference(AppUtils.calendarDay(from)).inDays;

  Map<String, Object?> toJson() => {
    'kind': isEvent ? 'event' : 'job',
    'id': id,
    'title': title,
    'dates': [for (final date in dates) date.toJson()],
  };
}

/// What the app leaves for the schedule widget, which works out the days
/// left by itself so that they stay right past midnight without the app.
class WidgetSchedule {
  WidgetSchedule._({
    required this.savedAt,
    required this.isSignedIn,
    required this.bookmarks,
    required this.hasPast,
  });

  /// Nobody signed in: no bookmarks to count down to.
  factory WidgetSchedule.signedOut({required DateTime now}) => WidgetSchedule._(
    savedAt: now,
    isSignedIn: false,
    bookmarks: const [],
    hasPast: false,
  );

  /// Keeps the nearest [maxItems] of [bookmarks]: dates to come, then events
  /// under way, then postings with no deadline.
  factory WidgetSchedule.of(
    List<WidgetScheduleItem> bookmarks, {
    required DateTime now,
    bool hasPast = false,
  }) {
    final upcoming = <(WidgetScheduleItem, DateTime)>[];
    final ongoing = <(WidgetScheduleItem, DateTime)>[];
    final undated = <WidgetScheduleItem>[];
    var past = hasPast;
    for (final item in bookmarks) {
      if (item.dates.isEmpty) {
        // An event with no date at all has nothing to show.
        if (!item.isEvent) undated.add(item);
        continue;
      }
      final next = item.next(now);
      if (next == null) {
        past = true;
      } else if (next.isOngoing) {
        ongoing.add((item, next.date.endsAt));
      } else {
        upcoming.add((item, next.date.passesAt));
      }
    }
    int byDate(
      (WidgetScheduleItem, DateTime) a,
      (WidgetScheduleItem, DateTime) b,
    ) {
      final order = a.$2.compareTo(b.$2);
      return order != 0 ? order : a.$1.id.compareTo(b.$1.id);
    }

    return WidgetSchedule._(
      savedAt: now,
      isSignedIn: true,
      bookmarks: [
        for (final (item, _) in upcoming..sort(byDate)) item,
        for (final (item, _) in ongoing..sort(byDate)) item,
        ...undated,
      ],
      hasPast: past,
    );
  }

  static const version = 1;
  static const maxItems = 30;

  final DateTime savedAt;
  final bool isSignedIn;

  /// All that are not over, the nearest first.
  final List<WidgetScheduleItem> bookmarks;

  /// Those of the [bookmarks] the widget gets.
  late final List<WidgetScheduleItem> items = bookmarks
      .take(maxItems)
      .toList(growable: false);

  /// Some bookmarks are over, which tells "all past" from "none".
  final bool hasPast;

  /// More bookmarks than [maxItems] were left out.
  bool get isCut => bookmarks.length > maxItems;

  /// The bookmark whose date comes first, if any is still to come.
  WidgetScheduleItem? upcoming(DateTime now) {
    final first = items.firstOrNull;
    final next = first?.next(now);
    return next == null || next.isOngoing ? null : first;
  }

  /// What still takes applications until a day that is known, by that day.
  List<(WidgetScheduleItem, WidgetNextDate)> closing(DateTime now) {
    final ahead = [
      for (final item in bookmarks)
        if (item.closing(now) case final closes?) (item, closes),
    ];
    return ahead..sort((a, b) {
      final order = a.$2.date.passesAt.compareTo(b.$2.date.passesAt);
      return order != 0 ? order : a.$1.id.compareTo(b.$1.id);
    });
  }

  /// The same without a bookmark that was just taken off.
  WidgetSchedule without(BookmarkedItem item) => WidgetSchedule._(
    savedAt: savedAt,
    isSignedIn: isSignedIn,
    bookmarks: [
      for (final bookmark in bookmarks)
        if (bookmark.isEvent != item.isEvent || bookmark.id != item.id)
          bookmark,
    ],
    hasPast: hasPast,
  );

  Map<String, Object?> toJson() => {
    'version': version,
    'savedAt': savedAt.toUtc().toIso8601String(),
    'isSignedIn': isSignedIn,
    'hasPast': hasPast,
    'isCut': isCut,
    'items': [for (final item in items) item.toJson()],
  };
}

/// How the schedule widget words a date.
abstract final class WidgetDayText {
  /// "오늘", "내일" or "D-5".
  static String relative(int daysLeft) => switch (daysLeft) {
    <= 0 => '오늘',
    1 => '내일',
    _ => 'D-$daysLeft',
  };

  /// What the date is of. With names hidden, it leaves out that it is about
  /// a job.
  static String kind(
    WidgetScheduleItem item,
    WidgetNextDate next, {
    bool hidesName = false,
  }) => switch (next.date.kind) {
    WidgetDateKind.opens => '모집 시작',
    WidgetDateKind.closes when hidesName => '마감',
    WidgetDateKind.closes => item.isEvent ? '모집 마감' : '채용 마감',
    WidgetDateKind.starts => '행사',
  };

  /// Stands for the title when names are hidden.
  static String hiddenTitle(WidgetNextDate next) => switch (next.date.kind) {
    WidgetDateKind.opens => '이름을 가린 모집',
    WidgetDateKind.closes => '이름을 가린 마감',
    WidgetDateKind.starts => '이름을 가린 행사',
  };
}
