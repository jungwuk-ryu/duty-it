// Resolve offset-free wire values before DateTime.parse can normalize them
// across a DST gap in the device's own time zone.
final _timeSeparator = RegExp('[Tt ]');
final _zoneSuffix = RegExp(r'(?:[zZ]|[+-]\d{2}(?::?\d{2})?)$');

DateTime? parseEventTimestamp(String? raw) {
  if (raw == null) return null;
  final input = raw.contains(_timeSeparator) ? raw : '${raw}T00:00:00';
  return DateTime.parse(_zoneSuffix.hasMatch(input) ? input : '$input+09:00');
}

// The event API uses Korean wall time when it omits an offset. Dart parses
// explicit offsets as UTC instants; device-local offsets must not be applied
// to the fields of an offset-free event.
extension EventTime on DateTime {
  static const _seoulOffset = Duration(hours: 9);

  /// Calendar components for display/comparison only, independent of device DST.
  DateTime get seoulWallTime => isUtc
      ? add(_seoulOffset)
      : DateTime.utc(
          year,
          month,
          day,
          hour,
          minute,
          second,
          millisecond,
          microsecond,
        );

  /// The actual instant to pass to the native calendar.
  DateTime get eventInstantUtc =>
      isUtc ? this : seoulWallTime.subtract(_seoulOffset);

  /// The instant at which a clock in Korea shows this time, for a wall time
  /// kept in UTC fields.
  DateTime get seoulInstant => subtract(_seoulOffset);
}

/// Today in Korea, as a calendar day held at midnight UTC.
DateTime kstToday({DateTime? now}) {
  final kstNow = (now ?? DateTime.now()).toUtc().seoulWallTime;
  return DateTime.utc(kstNow.year, kstNow.month, kstNow.day);
}

/// Whole days from today in Korea to the Korean calendar date of [date].
/// Offset-free values are read as Korean wall time, matching the APIs.
int kstDaysUntil(DateTime date, {DateTime? now}) {
  final kstDate = date.seoulWallTime;
  final targetDay = DateTime.utc(kstDate.year, kstDate.month, kstDate.day);
  return targetDay.difference(kstToday(now: now)).inDays;
}

/// Whether [wall] names only its day: a time of midnight or the minute before
/// it stands for the whole day.
bool isDateOnly(DateTime wall) =>
    (wall.hour == 0 && wall.minute == 0) ||
    (wall.hour == 23 && wall.minute == 59);

/// Whether [deadline] has passed. One that names only its day lasts through
/// that day.
bool hasDeadlinePassed(DateTime deadline, {DateTime? now}) =>
    isDateOnly(deadline.seoulWallTime)
    ? kstDaysUntil(deadline, now: now) < 0
    : !(now ?? DateTime.now()).isBefore(deadline.eventInstantUtc);
