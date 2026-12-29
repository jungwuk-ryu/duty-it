import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// A month of several people: names that stay in place, and the days beside
/// them, which are pushed along where they do not all fit.
class RosterTable extends StatefulWidget {
  const RosterTable({
    super.key,
    required this.month,
    required this.rows,
    required this.name,
    required this.cell,
    required this.today,
    this.firstDay = 1,
    this.leastDay = 17,
    this.onCell,
  });

  /// Its first day.
  final DateTime month;

  /// How many people there are.
  final int rows;

  /// Who has the row, counted from 0.
  final Widget Function(int row) name;

  /// What they do on a day, in a cell of the given size.
  final Widget Function(int row, DateTime day, Size size) cell;
  final DateTime today;

  /// The day that stands beside the names at first.
  final int firstDay;

  /// How narrow the days may get for a whole month to be in sight.
  final double leastDay;
  final void Function(int row, int day)? onCell;

  @override
  State<RosterTable> createState() => RosterTableState();
}

class RosterTableState extends State<RosterTable> {
  static const _dayWidth = 33.0;

  /// After the last day.
  static const _end = 12.0;
  static const _rowHeight = 34.0;
  static const _headHeight = 46.0;

  /// Made as soon as it is known how wide a day is.
  ScrollController? _days;
  double _day = _dayWidth;
  double _row = _rowHeight;
  double _head = _headHeight;

  @override
  void dispose() {
    _days?.dispose();
    super.dispose();
  }

  /// How wide each of [count] days is in [room]. Where not all of them can be
  /// in sight, the last one that is gets cut in half, so that it shows that
  /// there are more.
  static double _widthIn(double room, int count, {required double least}) {
    final even = (room - _end) / count;
    if (even >= least) return even;
    final whole = (room / _dayWidth - .5).floor();
    return whole < 1 ? _dayWidth : room / (whole + .5);
  }

  /// Brings a cell into sight, along with some of what is around it.
  void bringUp(int row, int day, {Duration? duration}) {
    final table = context.findRenderObject();
    if (table is! RenderBox || !table.hasSize) return;
    final time = duration ?? DuoMotion.durationOf(context);
    table.showOnScreen(
      rect: Rect.fromLTWH(
        0,
        _head + row * _row,
        table.size.width,
        _row,
      ).inflate(_row * 1.5),
      duration: time,
      curve: Curves.easeOutCubic,
    );
    final days = _days;
    if (days == null || !days.hasClients) return;
    final ScrollPosition(:pixels, :viewportDimension, :maxScrollExtent) =
        days.position;
    final left = (day - 1) * _day;
    final isInSight =
        left >= pixels + _day && left + _day * 2 <= pixels + viewportDimension;
    if (isInSight) return;
    final to = (left + _day / 2 - viewportDimension / 2)
        .clamp(0, maxScrollExtent)
        .toDouble();
    if (time == Duration.zero) return days.jumpTo(to);
    days.animateTo(to, duration: time, curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final RosterTable(:month, :rows) = widget;
    final days = DutyRoster.daysOf(month).toList();
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    _row = scaler.scale(_rowHeight);
    _head = scaler.scale(_headHeight);
    return SizedBox(
      height: _head + _row * rows,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: DutyStrip.nameWidthOf(context) + 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: _head),
                for (var row = 0; row < rows; row++)
                  SizedBox(height: _row, child: widget.name(row)),
              ],
            ),
          ),
          Expanded(
            // So many cells are better told of by the names.
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final room = constraints.maxWidth;
                  _day = _widthIn(
                    room,
                    days.length,
                    least: scaler.scale(widget.leastDay),
                  );
                  final controller = _days ??= ScrollController(
                    initialScrollOffset: math.min(
                      _day * (widget.firstDay - 1),
                      math.max(0, _day * days.length + _end - room),
                    ),
                  );
                  return GestureDetector(
                    onTapUp: widget.onCell == null ? null : _onTap,
                    child: ListView.builder(
                      controller: controller,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(right: _end),
                      itemExtent: _day,
                      itemCount: days.length,
                      itemBuilder: (context, index) => _column(days[index]),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onTap(TapUpDetails tap) {
    final Offset(:dx, :dy) = tap.localPosition;
    final row = (dy - _head) ~/ _row;
    final day = (dx + _days!.offset) ~/ _day + 1;
    if (dy < _head || row >= widget.rows) return;
    if (day > DutyRoster.daysIn(widget.month)) return;
    widget.onCell!(row, day);
  }

  Widget _column(DateTime day) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppUtils.isSameDay(day, widget.today)
          ? context.colors.mutedSurface
          : null,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      children: [
        SizedBox(
          height: _head,
          child: Center(
            child: StripDate(
              day,
              today: widget.today,
              size: math.min(13, _day * .62),
            ),
          ),
        ),
        for (var row = 0; row < widget.rows; row++)
          SizedBox(
            height: _row,
            child: widget.cell(row, day, Size(_day, _row)),
          ),
      ],
    ),
  );
}

/// Whose row of a [RosterTable] it is.
class RosterName extends StatelessWidget {
  const RosterName(
    this.name, {
    super.key,
    this.isStrong = false,
    required this.label,
    this.hint,
    this.onTap,
  });

  final String name;
  final bool isStrong;

  /// What a screen reader says of the whole row.
  final String label;

  /// What a tap does.
  final String? hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: onTap != null,
    label: label,
    hint: hint,
    excludeSemantics: true,
    onTap: onTap,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: StripName(name, isStrong: isStrong),
        ),
      ),
    ),
  );
}
