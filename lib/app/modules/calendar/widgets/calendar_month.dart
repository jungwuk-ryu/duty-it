import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_frame.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_header_section.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/decor_grid.dart';
import 'package:duty_it/app/modules/decor/models/entry_plans.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/decor/models/month_dress.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/decor/widgets/pixel_scene_view.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The weeks of a month, as tall as its room allows, on the paper and with the
/// things it is decorated with. Where even compact weeks do not fit, it
/// scrolls.
class CalendarMonth extends StatelessWidget {
  const CalendarMonth({
    super.key,
    required this.controller,
    required this.weekStarts,
    required this.frame,
    required this.scroll,
    this.dress = MonthDress.plain,
    this.groundIn = _none,
    this.below = 0,
    this.side = 0,
    this.foot,
  });

  final CustomCalendarController controller;

  /// The Sundays of its weeks, as calendar days.
  final List<DateTime> weekStarts;
  final CalendarMonthFrame frame;
  final ScrollController scroll;
  final MonthDress dress;

  /// How much of the ground of a scene is to show in so much room.
  final double Function(double room) groundIn;

  /// What of its height something else lies over, or its own corners take.
  final double below;

  /// The room at the sides of the weeks.
  final double side;

  /// What comes after the weeks.
  final Widget? foot;

  static double _none(double room) => 0;

  static const _titleTop = 7.0;
  static const _titleBottom = 3.0;

  /// The room the title taped on a month takes.
  static double titleHeightOf(BuildContext context) =>
      MonthTitleTape.heightOf(context) + _titleTop + _titleBottom;

  @override
  Widget build(BuildContext context) => Theme(
    data: dress.look?.theme ?? Theme.of(context),
    child: ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) => _month(context, constraints.biggest),
      ),
    ),
  );

  Widget _month(BuildContext context, Size size) {
    final room = size.height - below;
    final ground = groundIn(room);
    final weekHeight = frame.weekHeightIn(room, ground: ground);
    final MonthDress(:title, :days, :look, :scene) = dress;
    // The ground begins under the weeks. Its foot is out of sight where there
    // is no room for all of it.
    final hidden = scene == null
        ? 0.0
        : math.max(
            0.0,
            PixelSceneView.clearHeight(context, size.width) - ground - below,
          );
    return SingleChildScrollView(
      key: PageStorageKey('month-${controller.calendarMonth}'),
      primary: false,
      controller: scroll,
      // The paper does not come off the page.
      physics: look == null ? null : const ClampingScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: look == null ? 0 : size.height),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: -hidden,
              child: AnimatedSwitcher(
                duration: DuoMotion.durationOf(context),
                child: look == null
                    ? const SizedBox.expand()
                    : PaperFill(
                        // The scenes change into each other by themselves.
                        key: ValueKey(look.paper),
                        look,
                        moves: dress.sceneMoves,
                      ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: Column(
                children: [
                  if (title != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        12,
                        _titleTop,
                        12,
                        _titleBottom,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: MonthTitleTape(
                          title,
                          isNight: look?.inks.isNight,
                        ),
                      ),
                    ),
                  const CustomCalendarHeaderSection(),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Obx(() => _weeks(context, weekHeight)),
                      if (days != null)
                        Positioned.fill(
                          child: DecorLayer(
                            grid: _gridOf(
                              size.width - 2 * side,
                              weekHeight,
                              days,
                            ),
                            poseOn: _poseOn,
                            tapeTopOn: (at) => _tapeTopOn(at, weekHeight),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: ground),
                  ?foot,
                  SizedBox(height: below),
                ],
              ),
            ),
            if (scene != null && !dress.isWorkedOn && ground >= _button)
              Positioned(
                right: side + 4,
                bottom: below,
                child: SceneMotionButton(
                  isOn: dress.sceneMoves,
                  onTap: () => DecorController.current?.book.saveScenesMove(
                    !dress.sceneMoves,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The side of a round button with the room around it.
  static const _button = 44.0;

  Widget _weeks(BuildContext context, double height) {
    final selectedDay = controller.selectedDay;
    final chips = controller.chips.toList();
    controller.byDay.value;
    final today = AppUtils.calendarDay(DateTime.now());
    final animate = !MediaQuery.disableAnimationsOf(context);
    final border = context.colors.border;
    final rule = BorderSide(
      color: border.withValues(alpha: border.a * .7),
      width: 0,
    );
    return Column(
      children: [
        for (final (index, week) in weekStarts.indexed)
          DecoratedBox(
            decoration: BoxDecoration(
              border: index == 0 ? null : Border(top: rule),
            ),
            child: CustomCalendarWeekCell(
              weekStart: week,
              month: controller.calendarMonth,
              metrics: frame.metrics,
              height: height,
              chips: chips,
              entriesOn: controller.entriesOn,
              selectedDay: selectedDay,
              today: today,
              decor: dress.days,
              tapeRoom: dress.days?.hasTape(week) ?? false ? _tapeRoom : 0,
              isOnScene: dress.scene != null,
              onSelect: (day) => dress.isWorkedOn
                  ? DecorController.current?.choose(day)
                  : controller.selectDay(day, animate: animate),
            ),
          ),
      ],
    );
  }

  // ---------- What lies on the days ----------

  double get _tapeRoom => DecorGrid.tapeRoom * frame.metrics.decorScale;

  DecorGrid _gridOf(double width, double height, MonthDecor days) {
    final metrics = frame.metrics;
    final weeks = <DecorWeek>[];
    var top = 0.0;
    for (final sunday in weekStarts) {
      weeks.add((sunday: sunday, top: top, height: height));
      top += height + (days.hasTape(sunday) ? _tapeRoom : 0);
    }
    return DecorGrid(
      month: controller.calendarMonth,
      width: width,
      weeks: weeks,
      // On the edge of the marks.
      foot: metrics.numberFoot(isCompact: metrics.rowsFor(height) == 0) + 3,
      scale: metrics.decorScale,
    );
  }

  /// Under the marks of its days, or their dots.
  double _tapeTopOn(TapeAt at, double height) {
    final metrics = frame.metrics;
    final rows = metrics.rowsFor(height);
    if (rows == 0) return height;
    final first = at.start.weekday % 7;
    final last = first + at.tape.days - 1;
    final marks = layOutWeekOf(
      controller.calendarMonth,
      controller.chips,
      weekStart: DutyRoster.dayAfter(at.start, -first),
      rows: rows,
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
