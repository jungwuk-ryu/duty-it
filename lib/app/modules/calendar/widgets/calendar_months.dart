import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/open_months.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_frame.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_month.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:duty_it/app/modules/calendar/widgets/month_pages.dart';
import 'package:duty_it/app/modules/calendar/widgets/open_month.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The months of the calendar of somebody without a roster, one to a page.
class CalendarMonths extends StatefulWidget {
  const CalendarMonths({
    super.key,
    required this.months,
    required this.room,
    this.mostRows,
    required this.onDay,
  });

  final OpenMonths months;

  /// What there is for the weeks of each month to share.
  final double room;

  /// See [CalendarMonthFrame.mostRows].
  final int? mostRows;
  final void Function(DateTime day) onDay;

  @override
  State<CalendarMonths> createState() => _CalendarMonthsState();
}

class _CalendarMonthsState extends State<CalendarMonths> {
  final _calendar = Get.find<CalendarViewController>();
  late final PageController _pages = _calendar.openPages();

  @override
  void dispose() {
    _calendar.closePages(_pages);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final metrics = CalendarGridMetrics.of(context);
    final frame = CalendarMonthFrame(
      metrics: metrics,
      room: widget.room,
      mostRows: widget.mostRows,
    );
    double weekHeightIn(DateTime month) =>
        frame.weekHeightIn(dutyWeeksOf(month).length);
    return Obx(() {
      final decorating = DecorController.current;
      final decor = decorating != null && decorating.isShown
          ? decorating.decor
          : null;
      MonthDecor? decorOf(DateTime month) =>
          decor == null ? null : MonthDecor(decor, month);
      return MonthPages(
        pages: _pages,
        heightOf: (month) => CalendarMonth.heightOf(
          month,
          metrics: metrics,
          weekHeight: weekHeightIn(month),
          decor: decorOf(month),
        ),
        builder: (context, month) => OpenMonth(
          key: ValueKey(month),
          months: widget.months,
          month: month,
          builder: (context, controller) => CalendarMonth(
            controller: controller,
            metrics: metrics,
            weekHeight: weekHeightIn(month),
            decor: decorOf(month),
            isOnScene: decor?.hasGround(month) ?? false,
            onDay: widget.onDay,
          ),
        ),
      );
    });
  }
}
