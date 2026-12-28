import 'dart:math' as math;

import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';

/// How a month shares its room between its weeks, with the rows of marks they
/// have, and the ground of a scene under them.
class CalendarMonthFrame {
  const CalendarMonthFrame({
    required this.metrics,
    required this.weeks,
    required this.head,
    this.mostRows = CalendarGridMetrics.maxRows,
    this.mostGround = 0,
  });

  final CalendarGridMetrics metrics;

  /// How many weeks it has.
  final int weeks;

  /// What is over them, and between them for tapes.
  final double head;

  /// The rows of marks it has use for.
  final int mostRows;

  /// How much of its ground a scene shows at the best.
  final double mostGround;

  /// How high it is with so many rows of marks, or with dots in their place.
  double heightWith(int rows) => head + weeks * metrics.weekHeight(rows);

  /// The rows of marks that fit into [room]. The first comes before the ground
  /// of a scene, the others after it.
  int rowsIn(double room) {
    var rows = mostRows;
    while (rows > 0 && heightWith(rows) + (rows > 1 ? mostGround : 0) > room) {
      rows--;
    }
    return rows;
  }

  /// What so many [rows] of marks leave of [room] for the ground.
  double groundIn(double room, {required int rows}) =>
      (room - heightWith(rows)).clamp(0, mostGround);

  /// How high each week is in [room]. Where even compact ones are too high,
  /// the month has to scroll.
  double weekHeightIn(double room, {double ground = 0}) =>
      ((room - head - ground) / weeks).clamp(
        metrics.compactWeek,
        math.max(metrics.compactWeek, CalendarGridMetrics.maxWeekHeight),
      );
}
