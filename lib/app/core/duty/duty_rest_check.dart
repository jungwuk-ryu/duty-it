import 'package:duty_it/app/core/duty/duty_roster.dart';

/// Whether a month leaves time to recover, held against the ministry's
/// guideline for night work and the Labor Standards Act.
class DutyRestCheck {
  DutyRestCheck._({
    required this.gaps,
    required this.nightRuns,
    required this.restedNightRuns,
    required this.longShifts,
  });

  factory DutyRestCheck.of(DutyRoster roster, DateTime month) {
    bool isIn(DateTime day) =>
        day.year == month.year && day.month == month.month;

    final gaps = [
      for (final MapEntry(key: day, value: gap) in roster.shortRests.entries)
        if (isIn(day)) gap,
    ]..sort((a, b) => a.after.start.compareTo(b.after.start));

    // The rest after a run is known only once a duty after it is.
    final last = roster.work.lastOrNull;
    var runs = 0, rested = 0;
    final long = <DateTime>[];
    for (final shift in roster.shifts) {
      if (!isIn(shift.day)) continue;
      final overtime = roster.dayOf(shift.day).overtimeMinutes ?? 0;
      if (shift.minutes + overtime > longShiftMinutes) long.add(shift.day);
      if (!shift.isNight || roster.isNight(DutyRoster.dayAfter(shift.day))) {
        continue;
      }
      if (roster.nightRun(shift.day).index < 2) continue;
      if (last == null || !last.start.isAfter(shift.start)) continue;
      runs++;
      final tooShort = roster.shortRests.values.any(
        (gap) =>
            gap.reason == ShortRest.afterNights && gap.before.day == shift.day,
      );
      if (!tooShort) rested++;
    }
    return DutyRestCheck._(
      gaps: gaps,
      nightRuns: runs,
      restedNightRuns: rested,
      longShifts: long,
    );
  }

  static const longShiftMinutes = 12 * 60;

  /// The most nights in a row the guideline leaves room for.
  static const mostNightsInRow = 3;

  /// The rests that are too short before a duty of the month, the first first.
  final List<RestGap> gaps;

  /// Runs of two nights or more ending in the month with a duty known after
  /// them, and those of them followed by two full days.
  final int nightRuns;
  final int restedNightRuns;

  /// Days worked past twelve hours, overtime counted along.
  final List<DateTime> longShifts;

  List<RestGap> get underElevenHours => [
    for (final gap in gaps)
      if (gap.reason == ShortRest.underElevenHours) gap,
  ];

  /// The one to look at: the next that is still ahead at [now], or the last.
  RestGap? pressing(DateTime now) =>
      gaps.where((gap) => gap.after.start.isAfter(now)).firstOrNull ??
      gaps.lastOrNull;
}
