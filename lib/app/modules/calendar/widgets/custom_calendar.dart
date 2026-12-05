import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_event_card.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_header_section.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';

import 'package:get/get_state_manager/get_state_manager.dart';

class CustomCalendar extends StatefulWidget {
  final DateTime date;
  const CustomCalendar({super.key, required this.date});

  @override
  State<CustomCalendar> createState() => _CustomCalendarState();
}

class _CustomCalendarState extends State<CustomCalendar> {
  static const double _defaultMinSheetHeight = 184;
  static const double _minimumSheetHeight = 136;
  static const double _inlineEventsThreshold = 0.35;

  bool _showInlineEvents = true;
  final _sheetController = DraggableScrollableController();
  late final CustomCalendarController _controller;

  @override
  void initState() {
    super.initState();
    _controller = CustomCalendarController(widget.date)..init();
  }

  DateTime _startOfWeekSunday(DateTime date) {
    final int offset = date.weekday % 7;
    return AppUtils.calendarDay(date).subtract(Duration(days: offset));
  }

  List<DateTime> _getWeekStartsInMonth(DateTime monthDate) {
    final DateTime startOfMonth = AppUtils.startOfMonth(monthDate);
    final DateTime endOfMonth = AppUtils.endOfMonth(monthDate);

    final DateTime firstWeekStart = _startOfWeekSunday(startOfMonth);
    final int startOffset = startOfMonth.weekday % 7;
    final int daysInMonth = endOfMonth.day;
    final int weekCount = (startOffset + daysInMonth + 6) ~/ 7;

    return List.generate(
      weekCount,
      (i) => firstWeekStart.add(Duration(days: 7 * i)),
    );
  }

  @override
  void dispose() {
    _sheetController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<DateTime> weekStarts = _getWeekStartsInMonth(widget.date);

    return LayoutBuilder(
      builder: (context, constraints) {
        final fullCalendarHeight = _calendarHeight(
          context,
          weekStarts.length,
          showInlineEvents: true,
        );
        final compactCalendarHeight = _calendarHeight(
          context,
          weekStarts.length,
          showInlineEvents: false,
        );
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
                SizedBox(
                  width: leftWidth,
                  child: _calendar(
                    weekStarts,
                    showInlineEvents:
                        fullCalendarHeight <=
                        constraints.maxHeight - bottomInset,
                  ),
                ),
                SizedBox(width: gap),
                Expanded(
                  child: _CalendarEventSheet(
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
        final minSheetHeight = math.min(
          _defaultMinSheetHeight,
          math.max(_minimumSheetHeight, height - fullCalendarHeight),
        );
        final maxSheetHeight = math.min(
          height - 16,
          math.max(minSheetHeight + 160, height - compactCalendarHeight),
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
        final inlineEventsToggleExtent =
            minChildSize +
            ((maxChildSize - minChildSize) * _inlineEventsThreshold);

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
                  child: _calendar(
                    weekStarts,
                    showInlineEvents: _showInlineEvents,
                  ),
                ),
              ),
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (notification) {
                  if (notification.depth != 0) return false;
                  final shouldShowInlineEvents =
                      notification.extent < inlineEventsToggleExtent;
                  if (shouldShowInlineEvents == _showInlineEvents) {
                    return false;
                  }

                  setState(() {
                    _showInlineEvents = shouldShowInlineEvents;
                  });
                  return false;
                },
                child: DraggableScrollableSheet(
                  controller: _sheetController,
                  initialChildSize: minChildSize,
                  minChildSize: minChildSize,
                  maxChildSize: maxChildSize,
                  snap: true,
                  snapAnimationDuration: const Duration(milliseconds: 200),
                  builder: (_, scrollController) {
                    return _CalendarEventSheet(
                      controller: _controller,
                      scrollController: scrollController,
                      bottomInset: bottomInset,
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  double _calendarHeight(
    BuildContext context,
    int weekCount, {
    required bool showInlineEvents,
  }) =>
      MediaQuery.textScalerOf(context).scale(10) * 1.6 +
      8 +
      weekCount *
          CustomCalendarWeekCell.heightFor(
            context,
            showInlineEvents: showInlineEvents,
          );

  Widget _calendar(
    List<DateTime> weekStarts, {
    required bool showInlineEvents,
  }) => ClipRect(
    child: SingleChildScrollView(
      key: PageStorageKey('month-${widget.date}'),
      primary: false,
      child: Obx(
        () => Column(
          children: [
            const CustomCalendarHeaderSection(),
            const SizedBox(height: 8),
            for (final week in weekStarts)
              CustomCalendarWeekCell(
                date: week,
                calendarMonth: widget.date.month,
                events: _controller.events.toList(),
                controller: _controller,
                showInlineEvents: showInlineEvents,
              ),
          ],
        ),
      ),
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

/// The selected day's events, on a raised sheet under the month on phones and
/// on a card beside it on wide windows.
class _CalendarEventSheet extends StatelessWidget {
  const _CalendarEventSheet({
    required this.controller,
    this.scrollController,
    this.showHandle = true,
    this.bottomInset = 0,
  });

  static const _radius = 24.0;
  static const _padding = 20.0;

  final CustomCalendarController controller;
  final ScrollController? scrollController;
  final bool showHandle;

  /// How far the sheet runs on behind the floating tab bar, which its list
  /// leaves clear at the end.
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = showHandle
        ? const BorderRadius.vertical(top: Radius.circular(_radius))
        : BorderRadius.circular(_radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: dark ? const Color(0x47000000) : const Color(0x141F2937),
            blurRadius: 24,
            // A sheet rises from the foot of the page; a card sits on it.
            offset: Offset(0, showHandle ? -4 : 8),
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.border.withValues(alpha: .8)),
          borderRadius: radius,
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomScrollView(
          controller: scrollController,
          slivers: [
            PinnedHeaderSliver(
              child: ColoredBox(
                color: colors.surface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showHandle)
                      const AppBottomSheetHandle(
                        topPadding: 10,
                        bottomPadding: 12,
                      )
                    else
                      const SizedBox(height: _padding),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        _padding,
                        0,
                        _padding,
                        14,
                      ),
                      child: Obx(
                        () => _SelectedDayTitle(controller.currentDateTime),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                _padding,
                0,
                _padding,
                24 + bottomInset,
              ),
              sliver: Obx(() {
                final events = controller.getEventsByDay(
                  controller.currentDateTime,
                );
                if (events.isEmpty) {
                  return const SliverToBoxAdapter(
                    child: CustomCalendarEventCard(null),
                  );
                }
                return SliverList.separated(
                  itemCount: events.length,
                  itemBuilder: (_, index) =>
                      CustomCalendarEventCard(events[index]),
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

/// The selected date, with its weekday set back beside it.
class _SelectedDayTitle extends StatelessWidget {
  const _SelectedDayTitle(this.date);

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${date.month}월 ${date.day}일'),
          TextSpan(
            text: '  ${AppUtils.weekDay2Text(date.weekday)}요일',
            style: TextStyle(
              color: colors.muted,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
      style: TextStyle(
        color: colors.text,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -.4,
        height: 1.40,
      ),
    );
  }
}
