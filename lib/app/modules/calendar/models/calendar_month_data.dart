import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';

/// The kinds of dates the calendar can mark, each turned on or off above it.
enum CalendarLayer {
  eventDays('행사'),
  recruitment('모집'),
  jobs('채용');

  const CalendarLayer(this.label);

  final String label;

  /// The one [type] belongs to. Null for what is there for this person alone.
  static CalendarLayer? of(CalendarEntryType type) => switch (type) {
    CalendarEntryType.eventDays => eventDays,
    CalendarEntryType.recruitmentStart ||
    CalendarEntryType.recruitmentEnd => recruitment,
    CalendarEntryType.jobDeadline || CalendarEntryType.jobPosted => jobs,
    CalendarEntryType.firstDay ||
    CalendarEntryType.application ||
    CalendarEntryType.device => null,
  };
}

/// The layers turned on.
class CalendarLayers {
  const CalendarLayers({
    this.eventDays = true,
    this.recruitment = true,
    this.jobs = true,
  });

  final bool eventDays;
  final bool recruitment;
  final bool jobs;

  bool get any => eventDays || recruitment || jobs;

  bool contains(CalendarLayer layer) => switch (layer) {
    CalendarLayer.eventDays => eventDays,
    CalendarLayer.recruitment => recruitment,
    CalendarLayer.jobs => jobs,
  };

  bool shows(CalendarEntryType type) => switch (CalendarLayer.of(type)) {
    final layer? => contains(layer),
    null => true,
  };
}

/// What has loaded of one month: from a cache at first, then from the server.
class CalendarMonthData {
  const CalendarMonthData({
    this.events = const [],
    this.jobs,
    this.deviceEvents = const [],
    this.settled = false,
    this.failed = false,
  });

  final List<Event> events;

  /// Null when the month was loaded without its job postings.
  final List<JobPosting>? jobs;

  final List<dcp.Event> deviceEvents;

  /// Whether the server has answered, or could not be reached, so that what
  /// shows is all there is.
  final bool settled;

  /// Whether the server could not be reached.
  final bool failed;
}
