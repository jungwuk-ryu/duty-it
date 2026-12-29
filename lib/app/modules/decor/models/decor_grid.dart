import 'dart:math' as math;

import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// A week of a month as it is laid out: its Sunday, how far down it begins,
/// and how high it is without the room for a tape.
typedef DecorWeek = ({DateTime sunday, double top, double height});

/// Where the days of a month are, and where on them things are put. Every
/// calendar that can be decorated tells its own.
@immutable
class DecorGrid {
  const DecorGrid({
    required this.month,
    required this.width,
    required this.weeks,
    required this.foot,
    this.scale = 1,
    this.dateEnd,
  });

  /// The height an item takes at most. It reaches a little over the week it
  /// stands in.
  static const _itemHeight = 33.0;
  static const _itemUnit = 16.2;

  /// The days the sizes were drawn for.
  static const _usualCell = 52.0;

  final DateTime month;

  /// Of the seven days together.
  final double width;
  final List<DecorWeek> weeks;

  /// How far below the top of its week an item stands.
  final double foot;

  /// How much larger than usual the calendar's text is.
  final double scale;

  /// How far into a day its date reaches where that stands at the side, and
  /// everything after it is free. Null for a date in the middle.
  final double? dateEnd;

  double get cell => width / 7;

  bool contains(DateTime day) =>
      day.year == month.year && day.month == month.month;

  DecorWeek? _weekOf(DateTime day) {
    if (!contains(day)) return null;
    for (final week in weeks) {
      final column = day.difference(week.sunday).inDays;
      if (column >= 0 && column < 7) return week;
    }
    return null;
  }

  /// The day at [position]. The room a tape takes belongs to the week above.
  DateTime? dayAt(Offset position) {
    if (position.dx < 0 || position.dx >= width || position.dy < 0) return null;
    final week = weeks.where((week) => week.top <= position.dy).lastOrNull;
    if (week == null) return null;
    if (position.dy > week.top + week.height + tapeRoom * scale) return null;
    final day = DutyRoster.dayAfter(week.sunday, position.dx ~/ cell);
    return contains(day) ? day : null;
  }

  Rect? cellOf(DateTime day) {
    final week = _weekOf(day);
    if (week == null) return null;
    return Rect.fromLTWH(day.weekday % 7 * cell, week.top, cell, week.height);
  }

  // ---------- Items ----------

  /// Where an item of [shape] stands on [day], and how large one unit of it is:
  /// beside the date, on the edge of its duty.
  ({double unit, Rect rect})? itemOn(DateTime day, DecorShape shape) {
    final at = cellOf(day);
    if (at == null) return null;
    if (dateEnd case final dateEnd?) return _afterDate(at, dateEnd, shape);
    final isLast = day.weekday == DateTime.saturday;
    final fit = cell / _usualCell;
    final narrow = math.min(1.0, fit);
    // A larger date leaves less room beside it.
    final room = isLast ? 27 - 12 * (scale - 1) : 29.5 - 8 * (scale - 1);
    final unit = [
      _itemUnit,
      room * narrow / shape.width,
      _itemHeight / shape.height,
    ].reduce(math.min);
    final width = shape.width * unit;
    final height = shape.height * unit;
    // Its middle is between two dates. After the last there is only the edge
    // of the calendar.
    final reach = 23.2 * fit.clamp(.7, 1.25);
    final left = isLast
        ? math.min(reach - width / 2, 32.6 * narrow - width)
        : reach - width / 2;
    return (
      unit: unit,
      rect: Rect.fromLTWH(
        at.center.dx + left,
        at.top + foot - height,
        width,
        height,
      ),
    );
  }

  /// As large as the room between the date and the next day lets it be.
  ({double unit, Rect rect}) _afterDate(
    Rect at,
    double dateEnd,
    DecorShape shape,
  ) {
    final unit = [
      at.height >= 96 * scale ? 25.0 : 20.0,
      math.min(50, cell - dateEnd - 3) / shape.width,
      (foot - 1) / shape.height,
    ].reduce(math.min);
    final width = shape.width * unit;
    final height = shape.height * unit;
    return (
      unit: unit,
      rect: Rect.fromLTWH(
        at.left + math.max(cell * .67 - width / 2, dateEnd),
        at.top + foot - height,
        width,
        height,
      ),
    );
  }

  // ---------- Tapes ----------

  /// What a week with a tape is higher by.
  static const tapeRoom = 26.0;
  static const tapeHeight = 21.0;

  /// Where a tape lies, [below] the top of its week or, if that is not said,
  /// under everything its week has.
  Rect? tapeRect(TapeAt at, {double? below}) {
    final cells = cellOf(at.start);
    if (cells == null) return null;
    return Rect.fromLTWH(
      cells.left + 3,
      cells.top + math.min(below ?? double.infinity, cells.height + 3 * scale),
      at.tape.days * cell - 6,
      tapeHeight * scale,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DecorGrid &&
      other.month == month &&
      other.width == width &&
      other.foot == foot &&
      other.scale == scale &&
      other.dateEnd == dateEnd &&
      listEquals(other.weeks, weeks);

  @override
  int get hashCode =>
      Object.hash(month, width, foot, scale, dateEnd, Object.hashAll(weeks));
}
