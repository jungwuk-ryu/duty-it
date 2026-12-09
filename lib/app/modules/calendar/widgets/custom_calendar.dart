import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_agenda.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_header_section.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// One month, with the selected day's agenda under it on phones and beside
/// it on wide windows.
///
/// On phones the month takes the room the agenda leaves it, with as many
/// rows of marks as fit while the agenda shows the start of the day. Pulled
/// up, the agenda takes more of the page, and the month gives up rows of
/// marks for dots.
class CustomCalendar extends StatefulWidget {
  final DateTime date;
  const CustomCalendar({super.key, required this.date});

  @override
  State<CustomCalendar> createState() => _CustomCalendarState();
}

class _CustomCalendarState extends State<CustomCalendar> {
  /// The least of the agenda that shows under the month: the day and the
  /// start of what it holds.
  static const double _minPeek = 112;

  final _sheetController = DraggableScrollableController();
  late final CustomCalendarController _controller;
  late final List<DateTime> _weekStarts = _weeksOf(widget.date);

  @override
  void initState() {
    super.initState();
    _controller = CustomCalendarController(widget.date)..init();
  }

  @override
  void dispose() {
    _sheetController.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// The Sundays of the weeks the month covers, as calendar days.
  static List<DateTime> _weeksOf(DateTime month) {
    final first = DateTime.utc(month.year, month.month);
    final offset = first.weekday % 7;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final start = first.subtract(Duration(days: offset));
    return [
      for (var i = 0; i < (offset + days + 6) ~/ 7; i++)
        start.add(Duration(days: 7 * i)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = CalendarGridMetrics.of(context);
        final layout = DuoLayoutData.of(context);
        final fold = layout.verticalFold;
        // The floating tab bar, or the system's gesture area, at the foot of
        // the page.
        final bottomInset = MediaQuery.paddingOf(context).bottom;
        final textScale = math.max(
          1.0,
          MediaQuery.textScalerOf(context).scale(14) / 14,
        );
        final leftWidth = fold == null
            ? (constraints.maxWidth - 24) * 0.6
            : fold.left - layout.contentBounds.left - 12;
        final gap = 24.0 + (fold?.width ?? 0);
        final rightWidth = constraints.maxWidth - leftWidth - gap;
        if ((fold != null || constraints.maxWidth >= 840 * textScale) &&
            leftWidth >= 280 * textScale &&
            rightWidth >= 240 * textScale) {
          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: leftWidth, child: _month(metrics)),
                SizedBox(width: gap),
                Expanded(
                  child: CalendarAgenda(
                    controller: _controller,
                    showHandle: false,
                  ),
                ),
              ],
            ),
          );
        }
        // The sheet runs on behind the bottom inset, so it is sized for the
        // height above it and then extended by it.
        final height = math.max(1.0, constraints.maxHeight - bottomInset);
        final header = CustomCalendarHeaderSection.heightFor(context);
        double monthHeight(int rows) =>
            header + _weekStarts.length * metrics.weekHeight(rows);
        var rows = CalendarGridMetrics.maxRows;
        while (rows > 0 && height - monthHeight(rows) < _minPeek) {
          rows--;
        }
        final minSheetHeight = (height - monthHeight(rows)).clamp(
          _minPeek,
          math.max(_minPeek, height * .4),
        );
        final maxSheetHeight = math.min(
          height - 16,
          math.max(minSheetHeight + 160, height - monthHeight(0)),
        );

        final minVisible = (minSheetHeight / height).clamp(0.20, 0.55);
        final maxVisible = (maxSheetHeight / height).clamp(
          minVisible + 0.01,
          0.92,
        );
        double sheetSize(double visible) =>
            (visible * height + bottomInset) / constraints.maxHeight;
        final minChildSize = sheetSize(minVisible);
        final maxChildSize = sheetSize(maxVisible);

        return AdaptiveContent(
          maxWidth: double.infinity,
          screenLeft: layout.contentBounds.left,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _AboveSheetLayout(
                    sheet: _sheetController,
                    minSize: minChildSize,
                    maxSize: maxChildSize,
                  ),
                  child: _month(metrics),
                ),
              ),
              DraggableScrollableSheet(
                controller: _sheetController,
                initialChildSize: minChildSize,
                minChildSize: minChildSize,
                maxChildSize: maxChildSize,
                snap: true,
                snapAnimationDuration: const Duration(milliseconds: 200),
                builder: (_, scrollController) => CalendarAgenda(
                  controller: _controller,
                  scrollController: scrollController,
                  bottomInset: bottomInset,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// The month, its weeks as tall as its room allows. Where even compact
  /// weeks do not fit, it scrolls.
  Widget _month(CalendarGridMetrics metrics) => ClipRect(
    child: LayoutBuilder(
      builder: (context, constraints) {
        final header = CustomCalendarHeaderSection.heightFor(context);
        final weekHeight =
            ((constraints.maxHeight - header) / _weekStarts.length).clamp(
              metrics.compactWeek,
              CalendarGridMetrics.maxWeekHeight,
            );
        final animate = !MediaQuery.disableAnimationsOf(context);
        return SingleChildScrollView(
          key: PageStorageKey('month-${widget.date}'),
          primary: false,
          child: Obx(() {
            final selectedDay = _controller.selectedDay;
            final chips = _controller.chips.toList();
            _controller.byDay.value;
            final today = AppUtils.calendarDay(DateTime.now());
            final rule = BorderSide(
              color: context.colors.border.withValues(alpha: .7),
              width: 0,
            );
            return Column(
              children: [
                const CustomCalendarHeaderSection(),
                for (final (index, week) in _weekStarts.indexed)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: index == 0 ? null : Border(top: rule),
                    ),
                    child: CustomCalendarWeekCell(
                      weekStart: week,
                      month: widget.date,
                      metrics: metrics,
                      height: weekHeight,
                      chips: chips,
                      entriesOn: _controller.entriesOn,
                      selectedDay: selectedDay,
                      today: today,
                      onSelect: (day) =>
                          _controller.selectDay(day, animate: animate),
                    ),
                  ),
              ],
            );
          }),
        );
      },
    ),
  );
}

/// Fits the month into the room the agenda sheet leaves above it.
///
/// It follows the sheet in layout rather than by rebuilding: the sheet also
/// moves while it is being rebuilt, as when the window is resized, and a
/// rebuild requested then would come in the middle of one.
class _AboveSheetLayout extends SingleChildLayoutDelegate {
  _AboveSheetLayout({
    required this.sheet,
    required this.minSize,
    required this.maxSize,
  }) : super(relayout: sheet);

  final DraggableScrollableController sheet;
  final double minSize;
  final double maxSize;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = (sheet.isAttached ? sheet.size : minSize).clamp(
      minSize,
      maxSize,
    );
    return BoxConstraints.tightFor(
      width: constraints.maxWidth,
      height: constraints.maxHeight * (1 - size),
    );
  }

  @override
  bool shouldRelayout(_AboveSheetLayout oldDelegate) =>
      sheet != oldDelegate.sheet ||
      minSize != oldDelegate.minSize ||
      maxSize != oldDelegate.maxSize;
}
