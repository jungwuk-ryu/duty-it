import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_day_header.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:flutter/widgets.dart';

/// The sizes of the month grid, which grow with the text.
class CalendarGridMetrics {
  CalendarGridMetrics.of(BuildContext context)
    : _scaler = MediaQuery.textScalerOf(context);

  /// Rows of marks a week can have, however tall it is.
  static const maxRows = 5;

  /// How tall a week grows when there is room to spare, so that its marks
  /// stay close to their day.
  static const maxWeekHeight = 112.0;

  final TextScaler _scaler;

  double get diameter => math.max(23, _scaler.scale(13) * 1.3 + 6);

  double get dayRow => diameter + 3;

  double get chipHeight => _scaler.scale(11) * 1.2 + 4.8;

  double get rowExtent => chipHeight + 2;

  /// How much larger than usual what lies on the month is.
  double get decorScale => (_scaler.scale(12) / 12).clamp(1.0, 1.5);

  /// A week with [rows] rows of marks.
  double weekHeight(int rows) => dayRow + 2 + rows * rowExtent + 1;

  /// Where the marks of a row begin, from the top of the week.
  double markTop(int row) => dayRow + 2 + row * rowExtent;

  /// The rows of marks a week of [height] has room for.
  int rowsFor(double height) =>
      ((height - dayRow - 3 + .01) / rowExtent).floor().clamp(0, maxRows);
}

/// One week of the month: its days, and the marks of what they hold.
class CustomCalendarWeekCell extends StatelessWidget {
  const CustomCalendarWeekCell({
    super.key,
    required this.weekStart,
    required this.month,
    required this.metrics,
    required this.height,
    required this.chips,
    required this.entriesOn,
    required this.selectedDay,
    required this.today,
    required this.onSelect,
    this.decor,
    this.tapeRoom = 0,
    this.isOnScene = false,
  });

  /// Its Sunday, as a calendar day.
  final DateTime weekStart;
  final DateTime month;
  final CalendarGridMetrics metrics;
  final double height;

  /// The month's marks, of which the week draws its own.
  final List<CalendarChip> chips;
  final List<CalendarEntry> Function(DateTime day) entriesOn;
  final DateTime selectedDay;
  final DateTime today;
  final ValueChanged<DateTime> onSelect;

  /// What lies on the month's days, if anything does.
  final MonthDecor? decor;

  /// What the week is higher by for a tape under its marks.
  final double tapeRoom;

  /// Whether a picture is behind it, which the marks have to stand out from.
  final bool isOnScene;

  @override
  Widget build(BuildContext context) {
    final rows = metrics.rowsFor(height);
    final days = [for (var i = 0; i < 7; i++) weekStart.add(Duration(days: i))];
    final inMonth = [
      for (final day in days)
        day.year == month.year && day.month == month.month,
    ];
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, day) in days.indexed)
          Expanded(child: _dayHeader(day, inMonth[i])),
      ],
    );
    return SizedBox(
      height: height + tapeRoom,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columnWidth = constraints.maxWidth / 7;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (details) => onSelect(
              days[(details.localPosition.dx / columnWidth).floor().clamp(
                0,
                6,
              )],
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(top: 0, left: 0, right: 0, child: header),
                ..._marks(rows, columnWidth),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _dayHeader(DateTime day, bool inMonth) {
    final entries = inMonth ? entriesOn(day) : const <CalendarEntry>[];
    return DayHeader(
      date: day,
      metrics: metrics,
      inMonth: inMonth,
      isSelected: inMonth && day == selectedDay,
      isToday: day == today,
      count: entries.length,
      hasItem: decor?.hasItem(day) ?? false,
      notes: decor?.spokenOn(day) ?? const [],
      onTap: () => onSelect(day),
    );
  }

  Widget _dotsOf(DateTime day) {
    final hues = {for (final entry in entriesOn(day)) entry.type.hue};
    return _Dots([
      for (final hue in CalendarHue.values)
        if (hues.contains(hue)) hue,
    ], isPast: day.isBefore(today));
  }

  Iterable<Widget> _marks(int rows, double columnWidth) sync* {
    final layout = layOutWeekOf(month, chips, weekStart: weekStart, rows: rows);
    for (final (row, segments) in layout.indexed) {
      for (final segment in segments) {
        yield Positioned(
          left: segment.first * columnWidth,
          width: (segment.last - segment.first + 1) * columnWidth,
          top: metrics.markTop(row),
          height: metrics.chipHeight,
          child: ExcludeSemantics(
            // A number by itself would tell nothing of a day.
            child: segment.chip == null && rows == 1
                ? _dotsOf(weekStart.add(Duration(days: segment.first)))
                : _Mark(
                    segment,
                    height: metrics.chipHeight,
                    isPast: segment.chip?.lastDay.isBefore(today) ?? false,
                    isOnScene: isOnScene,
                  ),
          ),
        );
      }
    }
  }
}

/// What kinds of dates a day has, where there is no room to name them.
class _Dots extends StatelessWidget {
  const _Dots(this.hues, {required this.isPast});

  final List<CalendarHue> hues;
  final bool isPast;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 3,
      children: [
        for (final hue in hues)
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: isPast ? colors.disabled : colors.hueInk(hue),
              shape: BoxShape.circle,
            ),
          ),
      ],
    );
  }
}

/// A mark over one or more days, or the count of those a day has no room
/// for, in a soft band as the duties of a roster have. What begins is paler,
/// for what ends or takes place to stand out from it, and what is over has
/// lost its color.
class _Mark extends StatelessWidget {
  const _Mark(
    this.segment, {
    required this.height,
    required this.isPast,
    required this.isOnScene,
  });

  final CalendarSegment segment;
  final double height;
  final bool isPast;
  final bool isOnScene;

  static const _style = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    height: 1.20,
    letterSpacing: -.3,
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final chip = segment.chip;
    if (chip == null) {
      return Center(
        child: Text(
          '+${segment.more}',
          maxLines: 1,
          softWrap: false,
          style: _style.copyWith(color: colors.secondaryText),
        ),
      );
    }
    final hue = chip.type.hue;
    final isOpening = chip.type.tone == CalendarTone.opening;
    final ink = colors.hueText(hue);
    final (band, color) = isPast
        ? (colors.hueBand(CalendarHue.gray, opacity: .6), colors.muted)
        : (colors.hueBand(hue, opacity: isOpening ? .5 : 1), ink);
    final radius = Radius.circular(height / 2);
    final shape = BorderRadius.horizontal(
      left: segment.startsHere ? radius : Radius.zero,
      right: segment.endsHere ? radius : Radius.zero,
    );
    return Padding(
      padding: EdgeInsets.only(
        left: segment.startsHere ? 2 : 0,
        right: segment.endsHere ? 2 : 0,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          // On a picture everything needs a ground of its own.
          color: isOnScene ? colors.surface.withValues(alpha: .8) : null,
          borderRadius: shape,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: band, borderRadius: shape),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Center(child: _name(chip, _style.copyWith(color: color))),
          ),
        ),
      ),
    );
  }

  /// As the calendar with a roster has it: the part of a name that says most,
  /// where there is no room for all. A count or a step of an application
  /// leads its name and stays.
  Widget _name(CalendarChip chip, TextStyle style) {
    Text text(String name) => Text(
      name,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (chip.count > 1 || chip.type == CalendarEntryType.application) {
      return text(chip.label);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final full = DefaultTextStyle.of(context).style.merge(style);
        final scaler = MediaQuery.textScalerOf(context);
        bool fits(String name) {
          final painter = TextPainter(
            text: TextSpan(text: name, style: full),
            textScaler: scaler,
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width <= constraints.maxWidth;
        }

        return text(shortenToFit(chip.label, fits));
      },
    );
  }
}
