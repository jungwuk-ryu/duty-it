import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';

/// What a stretch of the day ahead is for.
enum RibbonUse {
  duty,
  commute,
  sleep,

  /// A night of sleep cut under six hours.
  shortSleep,
  nap,

  /// Two to six in the morning of a night shift.
  drowsy,
}

/// A time worth marking on the way through the day.
enum RibbonMark { leave, wake, caffeine }

typedef RibbonSpan = ({
  RibbonUse use,
  DateTime from,
  DateTime to,
  DutyType? type,
});
typedef RibbonPoint = ({RibbonMark mark, DateTime at});

/// The next twenty-four hours as a strip, from an hour before now: the shifts
/// in it and, once the way to work is known, the sleep and travel around them.
class DutyRibbon {
  const DutyRibbon._({
    required this.from,
    required this.to,
    required this.spans,
    required this.points,
  });

  factory DutyRibbon.at(
    DateTime now,
    DutyRoster roster, {
    DutyTiming timing = const DutyTiming(),
  }) {
    final from = DateTime.utc(now.year, now.month, now.day, now.hour - 1);
    final to = from.add(const Duration(days: 1));
    final spans = <RibbonSpan>[];
    final points = <RibbonPoint>[];
    void span(RibbonUse use, DateTime a, DateTime b, [DutyType? type]) {
      if (!b.isAfter(a) || !b.isAfter(from) || !a.isBefore(to)) return;
      spans.add((use: use, from: a, to: b, type: type));
    }

    void point(RibbonMark mark, DateTime at) {
      if (at.isAfter(from) && at.isBefore(to)) points.add((mark: mark, at: at));
    }

    // Sleep reaches half a day to either side of a shift.
    const reach = Duration(days: 1);
    final shifts = roster.shifts
        .where(
          (shift) =>
              shift.end.isAfter(from.subtract(reach)) &&
              shift.start.isBefore(to.add(reach)),
        )
        .toList();
    for (final (index, shift) in shifts.indexed) {
      final before = index == 0 ? null : shifts[index - 1];
      final after = index + 1 < shifts.length ? shifts[index + 1] : null;
      if (timing.leaveFor(shift) case final leave?) {
        span(RibbonUse.commute, leave, shift.start);
        span(
          RibbonUse.commute,
          shift.end,
          shift.end.add(Duration(minutes: timing.commuteMinutes!)),
        );
        point(RibbonMark.leave, leave);
      }
      if (shift.isNight) {
        // A shift that begins before it would end leaves no such sleep.
        if (after == null ||
            !after.start.isBefore(timing.sleepAfter(shift).to)) {
          final sleep = timing.sleepAfter(shift, next: after);
          span(RibbonUse.sleep, sleep.from, sleep.to);
          point(RibbonMark.wake, sleep.to);
        }
        final nap = timing.napBefore(shift);
        if (nap != null &&
            !roster.isNight(DutyRoster.dayAfter(shift.day, -1))) {
          span(RibbonUse.nap, nap.from, nap.to);
        }
      } else if (shift.type.kind != DutyKind.evening) {
        if (timing.wakeFor(shift) case final wake?) {
          var bed = wake.subtract(const Duration(minutes: 450));
          final home = before?.end.add(
            Duration(minutes: timing.commuteMinutes! + 20),
          );
          if (home != null && home.isAfter(bed)) bed = home;
          // Straight from a night into the next day there is no night's sleep.
          if (!(before != null && before.isNight && before.end.isAfter(bed))) {
            span(
              wake.difference(bed) < const Duration(hours: 6)
                  ? RibbonUse.shortSleep
                  : RibbonUse.sleep,
              bed,
              wake,
            );
          }
          point(RibbonMark.wake, wake);
        }
      }
      if (shift.isNight) {
        final morning = DutyRoster.dayAfter(shift.day);
        final two = morning.add(const Duration(hours: 2));
        final six = morning.add(const Duration(hours: 6));
        if (shift.start.isBefore(two) && !shift.end.isBefore(six)) {
          span(RibbonUse.drowsy, two, six);
        }
        final lastCoffee = DutyNow.lastCoffeeFor(shift);
        if (lastCoffee.isAfter(shift.start)) {
          point(RibbonMark.caffeine, lastCoffee);
        }
      }
      span(RibbonUse.duty, shift.start, shift.end, shift.type);
    }
    return DutyRibbon._(from: from, to: to, spans: spans, points: points);
  }

  final DateTime from;
  final DateTime to;

  /// In the order to draw them: a shift lies over the sleep around it.
  final List<RibbonSpan> spans;
  final List<RibbonPoint> points;

  /// Where [time] is along the strip, from 0 to 1.
  double at(DateTime time) =>
      (time.difference(from).inSeconds / const Duration(days: 1).inSeconds)
          .clamp(0.0, 1.0);
}
