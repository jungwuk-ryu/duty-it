import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_day_header.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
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

  double get diameter => math.max(22, _scaler.scale(12) * 1.3 + 6);

  double get dayRow => diameter + 3;

  double get chipHeight => _scaler.scale(9) * 1.2 + 3;

  double get rowExtent => chipHeight + 2;

  /// How much larger than usual what lies on the month is.
  double get decorScale => (_scaler.scale(12) / 12).clamp(1.0, 1.5);

  /// A week with only its numbers and dots.
  double get compactWeek => math.max(40, dayRow + 12);

  /// A week with [rows] rows of marks, or a compact one for none.
  double weekHeight(int rows) =>
      rows == 0 ? compactWeek : dayRow + 2 + rows * rowExtent + 1;

  /// Where the marks of a row begin, from the top of the week.
  double markTop(int row) => dayRow + 2 + row * rowExtent;

  /// How far down the number of a day reaches, in a compact week too.
  double numberFoot({required bool isCompact}) =>
      isCompact ? (compactWeek + diameter - dotsHeight) / 2 : dayRow - 1;

  /// The dots under the number of a day in a compact week, and the room to
  /// it.
  static const dotsHeight = 7.0;

  /// The rows of marks a week of [height] has room for.
  int rowsFor(double height) =>
      ((height - dayRow - 3 + .01) / rowExtent).floor().clamp(0, maxRows);
}

/// One week of the month: its days, and the marks of what they hold. Where
/// there is no room for a row of marks, each day shows dots instead.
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
          Expanded(child: _dayHeader(day, inMonth[i], compact: rows == 0)),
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
            child: rows == 0
                ? Align(alignment: Alignment.topCenter, child: header)
                : Stack(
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

  Widget _dayHeader(DateTime day, bool inMonth, {required bool compact}) {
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
      tones: compact
          ? [
              for (final tone in CalendarTone.values)
                if (entries.any(
                  (e) => e.type.tone == tone && !e.isOngoingOn(day),
                ))
                  tone,
            ]
          : null,
    );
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
          child: ExcludeSemantics(child: _Mark(segment, isOutlined: isOnScene)),
        );
      }
    }
  }
}

/// A mark over one or more days, or the count of those a day has no room
/// for.
class _Mark extends StatelessWidget {
  const _Mark(this.segment, {required this.isOutlined});

  final CalendarSegment segment;
  final bool isOutlined;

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
          style: TextStyle(
            color: colors.secondaryText,
            fontSize: 9,
            fontWeight: FontWeight.w600,
            height: 1.20,
          ),
        ),
      );
    }
    final tone = chip.type.tone;
    const radius = Radius.circular(3);
    return Padding(
      padding: EdgeInsets.only(
        left: segment.startsHere ? 2 : 0,
        right: segment.endsHere ? 2 : 0,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.toneFill(tone),
          border: isOutlined
              ? Border.all(color: colors.text.withValues(alpha: .16))
              : null,
          borderRadius: BorderRadius.horizontal(
            left: segment.startsHere ? radius : Radius.zero,
            right: segment.endsHere ? radius : Radius.zero,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              chip.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              style: TextStyle(
                color: colors.toneText(tone),
                fontSize: 9,
                fontWeight: FontWeight.w600,
                height: 1.20,
                letterSpacing: -.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
