import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';

/// What a date asks of the user, which sets its color: something to act on by
/// then, something taking place, something opening, or their own plans, those
/// that follow from applying for a job apart from the rest.
enum CalendarTone { application, deadline, event, opening, neutral }

/// The kinds of dates the calendar marks, in the order a day lists them.
enum CalendarEntryType {
  firstDay('첫 출근', CalendarTone.application),
  application('전형 일정', CalendarTone.application),
  recruitmentEnd('모집 마감', CalendarTone.deadline),
  eventDays('행사', CalendarTone.event),
  recruitmentStart('모집 시작', CalendarTone.opening),
  device('내 캘린더', CalendarTone.neutral),
  jobDeadline('채용 마감', CalendarTone.deadline),
  jobPosted('신규 공고', CalendarTone.opening);

  const CalendarEntryType(this.label, this.tone);

  final String label;
  final CalendarTone tone;

  bool get isJob => this == jobDeadline || this == jobPosted;

  /// Whether it is known without loading the month.
  bool get isKnown => this == firstDay || this == application;

  /// Whether it is there for this person alone, whatever is turned off above
  /// the calendar.
  bool get isOwn => isKnown || this == device;
}

/// The job an entry follows from applying for, and what of it.
typedef CalendarApplication = ({
  int posting,

  /// Null for the last day to apply.
  SelectionStep? step,

  /// Who hires, as short as a mark in the month needs it.
  String place,
});

/// One date on the calendar: the days an event runs, the moment its
/// applications open or close, a job posting going up or closing, what comes
/// after applying for a job, the first day at it, an event of the device's own
/// calendar, or an appointment that is in Duit alone.
class CalendarEntry {
  CalendarEntry({
    required this.type,
    required this.title,
    required this.startDate,
    required this.endDate,
    this.event,
    this.job,
    this.application,
    this.gathering,
    this.note,
    this.deviceEventId,
    this.deviceSeriesId,
    this.planId,
    this.isForeign = false,
  });

  /// Over a week, an event is a program, such as a semester of volunteering.
  /// The month marks only its first day and the agenda lists it as ongoing on
  /// the rest, so that long runs do not bury the dates in between.
  static const programDays = 7;

  /// The same for an event that is not bookmarked: of everything there is,
  /// what goes on all week would fill the month by itself.
  static const _othersProgramDays = 3;

  final CalendarEntryType type;
  final String title;

  /// Korean wall times for Duit dates, device times for the device's own.
  final DateTime startDate;
  final DateTime endDate;

  final Event? event;
  final JobPosting? job;
  final CalendarApplication? application;

  /// The friends who know of a first day, by the ID of their group.
  final int? gathering;

  /// What else there is to say of one's own.
  final String? note;

  /// The ID its device calendar shows it by: of this one of a repeating
  /// event, rather than of its first.
  final String? deviceEventId;

  /// The ID that all of a repeating event have in common.
  final String? deviceSeriesId;

  /// Whether it is in the device's calendar without being an appointment of
  /// one's own, such as somebody else's duty or what was called off.
  final bool isForeign;

  /// The ID of an appointment that the device's calendar knows nothing of.
  final String? planId;

  /// Whether it is known without loading the month.
  bool get isKnown => type.isKnown || planId != null;

  late final DateTime startDay = AppUtils.calendarDay(startDate);
  late final DateTime endDay = AppUtils.calendarDay(endDate);

  /// Whether it takes whole days rather than some hours.
  bool get isAllDay => takesWholeDays(startDate, endDate);

  /// Days it runs, counting both ends.
  int get dayCount => endDay.difference(startDay).inDays + 1;

  bool get isProgram =>
      type == CalendarEntryType.eventDays &&
      dayCount > (isBookmarked ? programDays : _othersProgramDays);

  bool get isBookmarked => event?.isBookmarked ?? job?.isBookmarked ?? false;

  /// The last day the month draws it on.
  DateTime get lastDrawnDay => isProgram ? startDay : endDay;

  bool includesDay(DateTime day) =>
      !day.isBefore(startDay) &&
      !day.isAfter(endDay) &&
      !(day != startDay && isProgram && !isBookmarked && isClosedBy(day));

  /// Whether nobody can apply any more by [day]. What is left of a program
  /// then concerns only those who are part of it.
  bool isClosedBy(DateTime day) =>
      event?.recruitmentEndAt?.seoulWallTime.isBefore(day) ?? false;

  /// Whether [day] falls in the middle of a program rather than on one of its
  /// dates.
  bool isOngoingOn(DateTime day) =>
      isProgram && day != startDay && includesDay(day);

  /// The same for the same date across reloads.
  String get key {
    final id =
        event?.id ?? job?.id ?? application?.posting ?? deviceEventId ?? planId;
    return '${type.name}:$id:${application?.step?.name ?? ''}$startDate';
  }

  /// The order of one day's entries: by kind, then by time.
  static int compareInDay(CalendarEntry a, CalendarEntry b) {
    final byType = a.type.index.compareTo(b.type.index);
    if (byType != 0) return byType;
    final byTime = a.startDate.compareTo(b.startDate);
    if (byTime != 0) return byTime;
    return a.title.compareTo(b.title);
  }

  /// The dates of a Duit event: the days it runs, and when its applications
  /// open and close.
  static List<CalendarEntry> forEvent(
    Event event, {
    bool eventDays = true,
    bool recruitment = true,
  }) {
    final entries = <CalendarEntry>[];
    final start = event.startAt?.seoulWallTime;
    if (eventDays && start != null) {
      var end = (event.endAt ?? event.startAt!).seoulWallTime;
      if (end.isBefore(start)) end = start;
      entries.add(
        CalendarEntry(
          type: CalendarEntryType.eventDays,
          title: event.title,
          startDate: start,
          endDate: end,
          event: event,
        ),
      );
    }
    if (recruitment) {
      final opens = event.recruitmentStartAt?.seoulWallTime;
      final closes = event.recruitmentEndAt?.seoulWallTime;
      // Applications that open and close on one day are marked once, by
      // their deadline.
      if (opens != null &&
          (closes == null || !AppUtils.isSameDay(opens, closes))) {
        entries.add(
          _moment(
            CalendarEntryType.recruitmentStart,
            event.title,
            opens,
            event: event,
          ),
        );
      }
      if (closes != null) {
        entries.add(
          _moment(
            CalendarEntryType.recruitmentEnd,
            event.title,
            closes,
            event: event,
          ),
        );
      }
    }
    return entries;
  }

  /// The dates of a job posting: when it went up and when it closes. One open
  /// until filled has only the first.
  static List<CalendarEntry> forJob(JobPosting job) {
    final posted = job.postedAt?.seoulWallTime;
    final closes = job.expiresAt?.seoulWallTime;
    return [
      if (posted != null &&
          (closes == null || !AppUtils.isSameDay(posted, closes)))
        _moment(CalendarEntryType.jobPosted, job.title, posted, job: job),
      if (closes != null)
        _moment(CalendarEntryType.jobDeadline, job.title, closes, job: job),
    ];
  }

  /// What follows from [candidacy], or the last day to apply while they still
  /// get ready to. [name] says who hires, and [place] the same in short.
  static List<CalendarEntry> forCandidacy(
    Candidacy candidacy, {
    required String name,
    required String place,
    DateTime? deadline,
    String? note,
  }) => [
    if (deadline != null && !candidacy.hasApplied)
      CalendarEntry(
        type: CalendarEntryType.application,
        title: '$name 지원 마감',
        startDate: deadline,
        endDate: deadline,
        application: (posting: candidacy.postingId, step: null, place: place),
        note: note,
      ),
    for (final step in SelectionStep.values)
      if (candidacy.schedule[step] case final days?)
        CalendarEntry(
          type: CalendarEntryType.application,
          title: '$name ${step.label}',
          startDate: days.first,
          endDate: days.last,
          application: (posting: candidacy.postingId, step: step, place: place),
          note: note,
        ),
  ];

  /// The first day at work, as told to the friends of [gathering].
  static CalendarEntry forFirstDay(
    DateTime day, {
    required int gathering,
    String? note,
  }) => CalendarEntry(
    type: CalendarEntryType.firstDay,
    title: CalendarEntryType.firstDay.label,
    startDate: day,
    endDate: day,
    gathering: gathering,
    note: note,
  );

  /// An event of the device's calendar.
  static CalendarEntry forDeviceEvent(
    dcp.Event event, {
    bool isForeign = false,
  }) => CalendarEntry(
    type: CalendarEntryType.device,
    title: event.title,
    startDate: event.startDate,
    endDate: _beforeMidnight(event.startDate, event.endDate),
    deviceEventId: event.instanceId,
    deviceSeriesId: event.isRecurring ? event.eventId : null,
    isForeign: isForeign,
  );

  /// What is over at midnight, as whole days are there too, has nothing to do
  /// with the day that begins then.
  static DateTime _beforeMidnight(DateTime start, DateTime end) =>
      end.hour == 0 && end.minute == 0 && !AppUtils.isSameDay(start, end)
      ? end.subtract(const Duration(minutes: 1))
      : end;

  /// An appointment kept in Duit under [id]. One without an end shows only when
  /// it begins.
  static CalendarEntry forPlan(String id, Plan plan) => CalendarEntry(
    type: CalendarEntryType.device,
    title: plan.title,
    startDate: plan.from,
    endDate: plan.to == null && !plan.isAllDay && plan.nights == 0
        ? plan.from
        : _beforeMidnight(plan.from, plan.until),
    planId: id,
  );

  static CalendarEntry _moment(
    CalendarEntryType type,
    String title,
    DateTime at, {
    Event? event,
    JobPosting? job,
  }) => CalendarEntry(
    type: type,
    title: title,
    startDate: at,
    endDate: at,
    event: event,
    job: job,
  );
}

/// Whether something runs from one midnight to another, or to the minute
/// before it.
bool takesWholeDays(DateTime start, DateTime end) =>
    start.hour == 0 && start.minute == 0 && isDateOnly(end);

/// One kind of entry on the selected day, as the agenda lists it.
class CalendarAgendaSection {
  const CalendarAgendaSection({
    required this.key,
    required this.label,
    required this.tone,
    required this.entries,
    this.limit,
  });

  /// Postings can come by the dozen on a day, so their sections open with a
  /// few; so do the programs running on through the day.
  static const jobLimit = 3;
  static const ongoingLimit = 2;

  final String key;
  final String label;
  final CalendarTone tone;
  final List<CalendarEntry> entries;

  /// How many it lists before it is expanded, or null for all of them.
  final int? limit;

  /// Groups the entries of [day] by kind, with programs that only run on
  /// through it last.
  static List<CalendarAgendaSection> forDay(
    DateTime day,
    List<CalendarEntry> entries,
  ) {
    final ongoing = [
      for (final entry in entries)
        if (entry.isOngoingOn(day)) entry,
    ];
    return [
      for (final type in CalendarEntryType.values)
        if (entries.where((e) => e.type == type && !e.isOngoingOn(day))
            case final ofType when ofType.isNotEmpty)
          CalendarAgendaSection(
            key: type.name,
            label: type.label,
            tone: type.tone,
            entries: ofType.toList(),
            limit: type.isJob ? jobLimit : null,
          ),
      if (ongoing.isNotEmpty)
        CalendarAgendaSection(
          key: 'ongoing',
          label: '진행 중인 행사',
          tone: CalendarTone.event,
          entries: ongoing,
          limit: ongoingLimit,
        ),
    ];
  }
}
