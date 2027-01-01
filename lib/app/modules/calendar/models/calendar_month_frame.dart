import 'dart:math' as math;

import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';

/// How high the weeks of a month are, so that the first screen shows all of
/// them and still tells what the chosen day has.
class CalendarMonthFrame {
  const CalendarMonthFrame({
    required this.metrics,
    required this.room,
    this.mostRows,
  });

  final CalendarGridMetrics metrics;

  /// What the window leaves for the weeks of a month.
  final double room;

  /// How many marks a day has room for at most, where what is under the weeks
  /// has more use for the rest.
  final int? mostRows;

  /// How much of the height for two marks a day there has to be for the page
  /// to go a little further down for them.
  static const _almost = .85;

  /// The height of each of so many [weeks]. They share the room, but every day
  /// can always name at least one thing.
  double weekHeightIn(int weeks) {
    final share = room / weeks;
    final two = metrics.weekHeight(2);
    final least = share >= two * _almost ? two : metrics.weekHeight(1);
    final most = switch (mostRows) {
      final rows? => metrics.weekHeight(rows),
      null => CalendarGridMetrics.maxWeekHeight,
    };
    return share.clamp(least, math.max(least, most));
  }
}
