import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/widgets/joined_cells.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The days ahead in a row, from today on, to fill in those someone is free.
class VolunteerDayStrip extends StatefulWidget {
  const VolunteerDayStrip({
    super.key,
    required this.today,
    required this.freeTime,
    required this.onTap,
    required this.onDayOver,
    this.margin = 0,
  });

  final DateTime today;
  final VolunteerFreeTime freeTime;
  final ValueChanged<DateTime> onTap;

  /// Called once [today] is over while the days are on screen.
  final VoidCallback onDayOver;

  /// How far the days run on past either side, to the edges of the screen.
  final double margin;

  @override
  State<VolunteerDayStrip> createState() => _VolunteerDayStripState();
}

class _VolunteerDayStripState extends State<VolunteerDayStrip> {
  final _scroll = ScrollController();
  double _width = 0;

  /// Whether the change to come is of a day tapped here, which is in sight as
  /// it is.
  bool _isTapped = false;

  /// Whether it was moved to days picked elsewhere, and not by hand since.
  bool _isMoved = false;
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    _showPicked(jumps: true);
    _waitForMidnight();
  }

  void _waitForMidnight() {
    _midnight?.cancel();
    _midnight = Timer(
      VolunteerListing.untilOver(widget.today),
      () => widget.onDayOver(),
    );
  }

  @override
  void didUpdateWidget(VolunteerDayStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isTapped = _isTapped;
    _isTapped = false;
    if (oldWidget.today != widget.today) {
      _waitForMidnight();
    } else if (setEquals(
      oldWidget.freeTime.covered(widget.today),
      widget.freeTime.covered(widget.today),
    )) {
      return;
    }
    if (!isTapped) _showPicked();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Days picked elsewhere may be out of sight. Once they are let go it starts
  /// at today again, unless it was moved by hand since.
  void _showPicked({bool jumps = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final picked = widget.freeTime.covered(widget.today);
      if (picked.isEmpty && !_isMoved) return;
      final position = _scroll.position;
      final pitch = _width / VolunteerFreeTime.reach;
      bool isInSight(DateTime day) {
        final left = day.difference(widget.today).inDays * pitch;
        return left >= position.pixels &&
            left + pitch <= position.pixels + position.viewportDimension;
      }

      if (picked.any(isInSight)) return;
      _isMoved = picked.isNotEmpty;
      final first = picked.isEmpty
          ? widget.today
          : picked.reduce((a, b) => a.isBefore(b) ? a : b);
      // With the day before it in sight too.
      final target = ((first.difference(widget.today).inDays - 1) * pitch)
          .clamp(0.0, position.maxScrollExtent);
      if (jumps || MediaQuery.disableAnimationsOf(context)) {
        position.jumpTo(target);
      } else {
        position.animateTo(
          target,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _width = JoinedCells.widthFor(
      context,
      columns: VolunteerFreeTime.reach,
      ems: 2.2,
    );
    final today = widget.today;
    return ClipRect(
      clipper: _SideMargins(widget.margin),
      child: NotificationListener<UserScrollNotification>(
        onNotification: (_) {
          _isMoved = false;
          return false;
        },
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: SizedBox(
            width: _width,
            child: JoinedCells<DateTime>(
              cells: [
                for (final (column, day) in VolunteerFreeTime.daysAhead(
                  today,
                ).indexed)
                  VolunteerDayCell.of(
                    context,
                    day,
                    today: today,
                    column: column,
                    hasCaption: true,
                  ),
              ],
              picked: widget.freeTime.covered(today),
              onTap: (day) {
                _isTapped = true;
                widget.onTap(day);
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// A day as a cell, in the strip above the list and in the calendar of its
/// filter.
abstract final class VolunteerDayCell {
  static JoinedCell<DateTime> of(
    BuildContext context,
    DateTime day, {
    required DateTime today,
    required int column,
    int row = 0,
    bool hasCaption = false,
  }) {
    final colors = context.colors;
    final weekday = Weekday.of(day);
    final isToday = day == today;
    final isHoliday = KoreanHolidays.isHoliday(day);
    return JoinedCell(
      value: day,
      column: column,
      row: row,
      caption: hasCaption ? (isToday ? '오늘' : weekday.shortName) : null,
      label: isToday && !hasCaption
          ? '오늘'
          // The first of a month says which.
          : day.day == 1
          ? '${day.month}/1'
          : '${day.day}',
      ink: isHoliday || weekday == Weekday.sunday
          ? colors.accent
          : weekday == Weekday.saturday
          ? colors.link
          : null,
      spoken: [
        '${day.month}월 ${day.day}일 ${weekday.shortName}요일',
        if (isToday) '오늘',
        if (isHoliday) '공휴일',
      ].join(', '),
    );
  }
}

/// Lets what scrolls sideways show in the margins, and nowhere beyond.
class _SideMargins extends CustomClipper<Rect> {
  const _SideMargins(this.margin);

  final double margin;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    -margin,
    -margin,
    size.width + margin,
    size.height + margin,
  );

  @override
  bool shouldReclip(_SideMargins oldClipper) => margin != oldClipper.margin;
}
