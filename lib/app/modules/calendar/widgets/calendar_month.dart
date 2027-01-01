import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:duty_it/app/modules/decor/models/decor_grid.dart';
import 'package:duty_it/app/modules/decor/models/entry_plans.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The weeks of a month with what their days have, and with the things it is
/// decorated with.
class CalendarMonth extends StatelessWidget {
  const CalendarMonth({
    super.key,
    required this.controller,
    required this.metrics,
    required this.weekHeight,
    required this.onDay,
    this.decor,
    this.isOnScene = false,
  });

  final CustomCalendarController controller;
  final CalendarGridMetrics metrics;

  /// Of each week, without the room for a tape.
  final double weekHeight;
  final ValueChanged<DateTime> onDay;

  /// Null for a month that has nothing on it.
  final MonthDecor? decor;

  /// Whether a picture is behind it.
  final bool isOnScene;

  /// How high [month] is.
  static double heightOf(
    DateTime month, {
    required CalendarGridMetrics metrics,
    required double weekHeight,
    MonthDecor? decor,
  }) =>
      dutyWeeksOf(month).length * weekHeight +
      (decor?.heightAt(metrics.decorScale) ?? 0);

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: CalendarPaper.marginOf(context)),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Obx(_weeks),
        if (decor case final decor?)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) => DecorLayer(
                grid: _gridOf(constraints.maxWidth, decor),
                poseOn: _poseOn,
                tapeTopOn: _tapeTopOn,
              ),
            ),
          ),
      ],
    ),
  );

  Widget _weeks() {
    final selectedDay = controller.selectedDay;
    final chips = controller.chips.toList();
    controller.byDay.value;
    final today = AppUtils.calendarDay(DateTime.now());
    return Column(
      children: [
        for (final week in dutyWeeksOf(controller.calendarMonth))
          CustomCalendarWeekCell(
            weekStart: week,
            month: controller.calendarMonth,
            metrics: metrics,
            height: weekHeight,
            chips: chips,
            entriesOn: controller.entriesOn,
            selectedDay: selectedDay,
            today: today,
            decor: decor,
            tapeRoom: decor?.hasTape(week) ?? false ? _tapeRoom : 0,
            isOnScene: isOnScene,
            onSelect: onDay,
          ),
      ],
    );
  }

  // ---------- What lies on the days ----------

  double get _tapeRoom => DecorGrid.tapeRoom * metrics.decorScale;

  DecorGrid _gridOf(double width, MonthDecor decor) {
    final weeks = <DecorWeek>[];
    var top = 0.0;
    for (final sunday in dutyWeeksOf(controller.calendarMonth)) {
      weeks.add((sunday: sunday, top: top, height: weekHeight));
      top += weekHeight + (decor.hasTape(sunday) ? _tapeRoom : 0);
    }
    return DecorGrid(
      month: controller.calendarMonth,
      width: width,
      weeks: weeks,
      // On the edge of the marks.
      foot: metrics.dayRow + 2,
      scale: metrics.decorScale,
    );
  }

  /// Under the marks of its days.
  double _tapeTopOn(TapeAt at) {
    final first = at.start.weekday % 7;
    final last = first + at.tape.days - 1;
    final marks = layOutWeekOf(
      controller.calendarMonth,
      controller.chips,
      weekStart: DutyRoster.dayAfter(at.start, -first),
      rows: metrics.rowsFor(weekHeight),
    );
    final used =
        1 +
        marks.lastIndexWhere(
          (row) => row.any((mark) => mark.first <= last && mark.last >= first),
        );
    return metrics.markTop(used) + 1;
  }

  ItemPose _poseOn(DateTime day) {
    final keepsToBookmarks =
        Get.find<CalendarViewController>().showsBookmarksOnly;
    return ItemPoses.onPlans(
      day,
      (day) => EntryPlans.on(
        day,
        controller.entriesOn(day),
        keepsToBookmarks: keepsToBookmarks,
      ),
    );
  }
}
