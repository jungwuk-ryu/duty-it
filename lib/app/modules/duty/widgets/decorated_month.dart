import 'dart:math' as math;

import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/decor/models/decor_grid.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:flutter/material.dart';

/// The days of a [month], with the stickers and tapes somebody put on them.
class DecoratedMonth extends StatelessWidget {
  const DecoratedMonth({
    super.key,
    required this.month,
    required this.metrics,
    required this.decor,
    required this.readRoster,
    required this.readChips,
    required this.child,
  });

  final DateTime month;
  final DutyGridMetrics metrics;

  /// Null where none of it is shown.
  final MonthDecor? decor;

  /// Read while the stickers are laid out, which follow what they say.
  final DutyRoster Function() readRoster;
  final List<CalendarChip> Function() readChips;

  /// The days themselves.
  final Widget child;

  /// The weeks with the room for their tapes, [width] across.
  DecorGrid _gridOf(double width, MonthDecor decor) {
    final weeks = <DecorWeek>[];
    var top = 0.0;
    for (final sunday in dutyWeeksOf(month)) {
      weeks.add((sunday: sunday, top: top, height: metrics.weekHeight));
      top += metrics.weekHeight;
      if (decor.hasTape(sunday)) top += DecorGrid.tapeRoom * metrics.scale;
    }
    return DecorGrid(
      month: month,
      width: width,
      weeks: weeks,
      // On the edge of the duties.
      foot: metrics.capsuleTop + 4 * metrics.scale,
      scale: metrics.scale,
      dateEnd: metrics.isWide
          ? DutyGridMetrics.dateLeft + metrics.dateWidth
          : null,
    );
  }

  /// Under the names of its days, or in their place where there are none.
  double _tapeTopOn(TapeAt at) {
    final first = at.start.weekday % 7;
    final marks = DutyWeekMarks.of(
      readChips(),
      weekStart: DutyRoster.dayAfter(at.start, -first),
      rows: math.max(1, metrics.lines),
    );
    return metrics.marksTop +
        marks.linesOver(first, first + at.tape.days - 1) * metrics.markStep +
        2 * metrics.scale;
  }

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      child,
      if (decor case final decor?)
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) => DecorLayer(
              grid: _gridOf(constraints.maxWidth, decor),
              poseOn: (day) => ItemPoses.onRoster(day, readRoster()),
              tapeTopOn: _tapeTopOn,
            ),
          ),
        ),
    ],
  );
}
