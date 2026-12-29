import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_frame.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_agenda.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_month.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_header_section.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/month_dress.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_sight.dart';
import 'package:duty_it/app/modules/decor/widgets/pixel_scene_view.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';

/// One month, with the selected day's agenda under it on phones and beside
/// it on wide windows.
///
/// On phones the month takes the room the agenda leaves it, with as many
/// rows of marks as fit while the agenda shows the start of the day. Pulled
/// up, the agenda takes more of the page, and the month gives up rows of
/// marks for dots. While the month is decorated it has the room to itself.
class CustomCalendar extends StatefulWidget {
  final DateTime date;

  /// What the tab bar takes at the foot of the page. Other things there are
  /// higher for a while, which is no reason for the agenda to move.
  final double? barInset;

  const CustomCalendar({super.key, required this.date, this.barInset});

  @override
  State<CustomCalendar> createState() => _CustomCalendarState();
}

class _CustomCalendarState extends State<CustomCalendar> with DecorSight {
  /// The least of the agenda that shows under the month: the day and the
  /// start of what it holds. Less of that makes room for a scene.
  static const double _minPeek = 112;
  static const double _peekUnderScene = 96;

  /// Room for what stands after the number of the last day of a week.
  static const _side = 6.0;

  /// The paper goes on behind the round corners of the agenda.
  static const _agendaCorner = 24.0;

  /// The room between a paper and the tools over which it ends.
  static const _toolGap = 8.0;

  final _sheetController = DraggableScrollableController();
  final _monthScroll = ScrollController();
  late final CustomCalendarController _controller;
  late final List<DateTime> _weekStarts = _weeksOf(widget.date);

  /// The size of the agenda when it is not pulled up.
  double? _rest;

  @override
  void initState() {
    super.initState();
    _controller = CustomCalendarController(widget.date)..init();
  }

  @override
  void dispose() {
    _sheetController.dispose();
    _monthScroll.dispose();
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
    final decor = decorating;
    if (decor == null) return _page(MonthDress.plain);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Obx(() => _page(MonthDress.of(decor, widget.date, isDark: isDark)));
  }

  /// The agenda makes way while the month is worked on, and comes back.
  Widget _page(MonthDress dress) {
    // Only a scene asks how many there are: it shows more where the marks need
    // less.
    final mostRows = dress.scene == null
        ? CalendarGridMetrics.maxRows
        : _rowsOfMarks();
    return _Turn(
      isOn: dress.isWorkedOn,
      // The choice of a paper shows all of it.
      builder: (away) => _Turn(
        isOn: dress.tool == DecorTool.paper,
        builder: (open) => LayoutBuilder(
          builder: (context, constraints) => _layOut(
            context,
            constraints,
            dress,
            mostRows: mostRows,
            away: away,
            open: open,
          ),
        ),
      ),
    );
  }

  /// The most rows of marks one of the weeks has use for. One is kept for what
  /// is still to come.
  int _rowsOfMarks() => [
    for (final week in _weekStarts)
      layOutWeekOf(
        widget.date,
        _controller.chips,
        weekStart: week,
        rows: CalendarGridMetrics.maxRows,
      ).where((row) => row.isNotEmpty).length,
  ].fold(1, math.max);

  Widget _layOut(
    BuildContext context,
    BoxConstraints constraints,
    MonthDress dress, {
    required int mostRows,
    required double away,
    required double open,
  }) {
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
    final isWide =
        (fold != null || constraints.maxWidth >= 840 * textScale) &&
        leftWidth >= 280 * textScale &&
        rightWidth >= 240 * textScale;
    final MonthDress(:look, :scene, :isWorkedOn) = dress;
    // The tools it is decorated with stand beside it in a large window.
    final hasColumn = AdaptiveLayout.hasColumn(context);
    final toolsBeside = hasColumn ? SheetColumn.width * away : 0.0;
    final frame = CalendarMonthFrame(
      metrics: metrics,
      weeks: _weekStarts.length,
      head:
          CustomCalendarHeaderSection.heightFor(context) +
          (dress.title == null ? 0 : CalendarMonth.titleHeightOf(context)) +
          (dress.days?.heightAt(metrics.decorScale) ?? 0),
      mostRows: mostRows,
      mostGround: scene == null
          ? 0
          : PixelSceneView.clearHeight(
              context,
              isWide ? leftWidth : constraints.maxWidth,
            ),
    );
    if (isWide) {
      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              // The tools take a little more than the agenda in a small window.
              width: math.min(
                leftWidth,
                constraints.maxWidth - toolsBeside - _toolGap,
              ),
              child: _monthBeside(frame, dress, open: open),
            ),
            SizedBox(width: gap),
            Expanded(
              child: GivesWay(
                isAway: isWorkedOn && hasColumn,
                child: CalendarAgenda(
                  controller: _controller,
                  showHandle: false,
                ),
              ),
            ),
          ],
        ),
      );
    }
    // The sheet runs on behind the bottom inset, so it is sized for the
    // height above it and then extended by it.
    final barInset = widget.barInset ?? bottomInset;
    final height = math.max(1.0, constraints.maxHeight - barInset);
    final peek = scene == null ? _minPeek : _peekUnderScene;
    final rows = frame.rowsIn(height - peek);
    final ground = frame.groundIn(height - peek, rows: rows);
    final minSheetHeight = (height - frame.heightWith(rows) - ground).clamp(
      peek,
      math.max(peek, height * .4),
    );
    final maxSheetHeight = math.min(
      height - 16,
      math.max(minSheetHeight + 160, height - frame.heightWith(0)),
    );

    final minVisible = (minSheetHeight / height).clamp(
      scene == null ? 0.20 : 0.15,
      0.55,
    );
    final maxVisible = (maxSheetHeight / height).clamp(minVisible + 0.01, 0.92);
    double sheetSize(double visible) =>
        (visible * height + barInset) / constraints.maxHeight;
    final minChildSize = sheetSize(minVisible);
    final maxChildSize = sheetSize(maxVisible);
    _keepAtRest(minChildSize);

    // Over the tools a paper shows its lower corners.
    final corner = look == null ? 0.0 : 26.0;
    final alone = math.max(
      1.0,
      constraints.maxHeight - bottomInset - (look == null ? 0 : _toolGap),
    );
    final margin = corner / 2;
    final groundAlone = _groundIn(frame, alone - margin, open);
    final sheet = _sheetController.isAttached
        ? _sheetController.size
        : minChildSize;

    final page = AdaptiveContent(
      maxWidth: double.infinity,
      screenLeft: layout.contentBounds.left,
      child: Stack(
        // Also while the agenda is away.
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: _AboveSheetLayout(
                sheet: _sheetController,
                minSize: minChildSize,
                maxSize: maxChildSize,
                behind: look == null ? 0 : _agendaCorner,
                alone: alone,
                away: away,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(corner * away),
                ),
                child: CalendarMonth(
                  controller: _controller,
                  weekStarts: _weekStarts,
                  frame: frame,
                  scroll: _monthScroll,
                  dress: dress,
                  groundIn: (room) => lerpDouble(
                    frame.groundIn(room, rows: rows),
                    groundAlone,
                    away,
                  )!,
                  below: look == null
                      ? 0
                      : lerpDouble(_agendaCorner, margin, away)!,
                  side: dress.days == null ? 0 : _side,
                  foot: dress.tool == DecorTool.dDay
                      ? DDayCard(
                          month: widget.date,
                          onDay: _controller.selectDay,
                        )
                      : null,
                ),
              ),
            ),
          ),
          Offstage(
            offstage: away == 1,
            child: IgnorePointer(
              ignoring: isWorkedOn,
              child: ExcludeSemantics(
                excluding: isWorkedOn,
                child: FractionalTranslation(
                  translation: Offset(0, away * (sheet + .05)),
                  child: DraggableScrollableSheet(
                    controller: _sheetController,
                    initialChildSize: minChildSize,
                    minChildSize: minChildSize,
                    maxChildSize: maxChildSize,
                    snap: true,
                    snapAnimationDuration: const Duration(milliseconds: 200),
                    builder: (_, scrollController) => CalendarAgenda(
                      controller: _controller,
                      scrollController: scrollController,
                      bottomInset: barInset,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.only(right: toolsBeside),
      child: page,
    );
  }

  /// A paper changes how much of the agenda shows. Where it was not pulled up,
  /// it is not to look as if it were.
  void _keepAtRest(double size) {
    final before = _rest;
    _rest = size;
    if (before == null || before == size || !_sheetController.isAttached) {
      return;
    }
    if ((_sheetController.size - before).abs() > .001) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _sheetController.isAttached) {
        _sheetController.jumpTo(_rest!);
      }
    });
  }

  /// What of the ground a month shows that has the [room] to itself.
  static double _groundIn(CalendarMonthFrame frame, double room, double open) =>
      lerpDouble(
        frame.groundIn(room, rows: frame.rowsIn(room)),
        frame.mostGround,
        open,
      )!;

  /// The month in a wide window, where a paper is a sheet of its own.
  Widget _monthBeside(
    CalendarMonthFrame frame,
    MonthDress dress, {
    required double open,
  }) {
    const margin = EdgeInsets.fromLTRB(12, 10, 0, 12);
    const corner = 8.0;
    final look = dress.look;
    final month = CalendarMonth(
      controller: _controller,
      weekStarts: _weekStarts,
      frame: frame,
      scroll: _monthScroll,
      dress: dress,
      groundIn: (room) => _groundIn(frame, room, open),
      below: look == null ? 0 : corner,
      side: dress.days == null ? 0 : _side,
    );
    if (look == null) return month;
    return Padding(
      padding: margin,
      child: PaperCard(look: look, child: month),
    );
  }

  @override
  void seeDecor(DecorController decor) {
    if (!_monthScroll.hasClients || !decor.isInMonth(_weekStarts[1])) return;
    final position = _monthScroll.position;
    var target = 0.0;
    switch (decor.tool.value) {
      case DecorTool.paper:
        // The ground of a scene is at the foot.
        if (decor.decor.sceneOf(widget.date) != null) {
          target = position.maxScrollExtent;
        }
      case DecorTool.text when decor.writesTitle.value:
        break;
      case DecorTool.dDay:
        // So is the card with the count.
        target = position.maxScrollExtent;
        continue day;
      day:
      case _:
        final frame = decor.frameKey.currentContext?.findRenderObject();
        final viewport = RenderAbstractViewport.maybeOf(frame);
        if (frame != null && viewport != null) {
          final foot = viewport.getOffsetToReveal(frame, 1).offset;
          final top = viewport.getOffsetToReveal(frame, 0).offset;
          target = math.min(math.max(target, foot + 16), top - 8);
        }
    }
    target = target.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(target);
    } else {
      position.animateTo(
        target,
        duration: DuoMotion.durationOf(context),
        curve: DuoMotion.curve,
      );
    }
  }
}

/// Goes softly from 0 to 1 once something is on, and back.
class _Turn extends StatelessWidget {
  const _Turn({required this.isOn, required this.builder});

  final bool isOn;
  final Widget Function(double t) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: isOn ? 1 : 0),
    duration: DuoMotion.durationOf(context),
    curve: DuoMotion.curve,
    builder: (_, t, _) => builder(t),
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
    required this.behind,
    required this.alone,
    required this.away,
  }) : super(relayout: sheet);

  final DraggableScrollableController sheet;
  final double minSize;
  final double maxSize;

  /// How far the month goes on behind the sheet.
  final double behind;

  /// The height it has without the sheet, and how far that is away.
  final double alone;
  final double away;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = (sheet.isAttached ? sheet.size : minSize).clamp(
      minSize,
      maxSize,
    );
    return BoxConstraints.tightFor(
      width: constraints.maxWidth,
      height: lerpDouble(
        constraints.maxHeight * (1 - size) + behind,
        alone,
        away,
      ),
    );
  }

  @override
  bool shouldRelayout(_AboveSheetLayout oldDelegate) =>
      sheet != oldDelegate.sheet ||
      minSize != oldDelegate.minSize ||
      maxSize != oldDelegate.maxSize ||
      behind != oldDelegate.behind ||
      alone != oldDelegate.alone ||
      away != oldDelegate.away;
}
