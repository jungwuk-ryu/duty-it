import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/decor_grid.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/eager_pan_recognizer.dart';
import 'package:duty_it/app/widgets/pinch_recognizer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The months of the roster, one to a page. The height follows the weeks of
/// the month that comes in, so that what is below never jumps. While the
/// roster is painted a finger paints instead of turning the page. Two fingers
/// that move apart make room for more names.
class DutyMonths extends StatefulWidget {
  const DutyMonths({
    super.key,
    required this.today,
    required this.onDay,
    this.room,
  });

  final DateTime today;
  final ValueChanged<DateTime> onDay;

  /// What the weeks of a wide window share. They have as many names as fit
  /// then, instead of as many as somebody asks for.
  final Size? room;

  @override
  State<DutyMonths> createState() => _DutyMonthsState();
}

class _DutyMonthsState extends State<DutyMonths>
    with SingleTickerProviderStateMixin {
  /// The sizes of a day, by how many names it has room for.
  static const _sizes = [0, 1, 3];

  final _calendar = Get.find<CalendarViewController>();
  final _space = Get.find<DutySpaceController>();
  final _store = Get.find<DutyStore>();
  late final PageController _pages = _calendar.openPages();

  /// Where among the [_sizes] the days are, or between which.
  late final AnimationController _size;
  late final Listenable _shape;
  late final Worker _choices;
  _Pinch? _pinch;

  @override
  void initState() {
    super.initState();
    _size = AnimationController(
      vsync: this,
      upperBound: _sizes.length - 1.0,
      value: _chosenSize.toDouble(),
    )..addListener(() => _pinch?.hold(_height(null)));
    _shape = Listenable.merge([_pages, _size]);
    _choices = ever(_store.nameLines, (_) => _settle());
  }

  @override
  void dispose() {
    _choices.dispose();
    _size.dispose();
    _calendar.closePages(_pages);
    super.dispose();
  }

  int get _chosenSize => math.max(0, _sizes.indexOf(_store.nameLines.value));

  /// A friend's days take one line, whatever the names would.
  DutyGridMetrics _metrics(DateTime month, Decor? decor) =>
      switch (widget.room) {
        final room? => _share(room, month, decor),
        null => _metricsAt(
          !_space.isPainting.value && friendBesideMe() != null
              ? 1
              : _size.value,
          month,
        ),
      };

  /// An equal part of the [room] for each week, as long as its days do not
  /// stand on end.
  DutyGridMetrics _share(Size room, DateTime month, Decor? decor) {
    final day = (room.width - 2 * CalendarPaper.marginOf(context)) / 7;
    final free = room.height - _tapesOf(month, decor);
    return DutyGridMetrics.wide(
      context,
      week: math.min(
        math.max(126 * DutyGridMetrics.scaleOf(context), day * 1.2),
        math.max(0.0, free / dutyWeeksOf(month).length).floorToDouble(),
      ),
    );
  }

  double _tapesOf(DateTime month, Decor? decor) => decor == null
      ? 0
      : MonthDecor(decor, month).heightAt(DutyGridMetrics.scaleOf(context));

  DutyGridMetrics _metricsAt(double size, DateTime month) {
    DutyGridMetrics of(int size) =>
        DutyGridMetrics.of(context, lines: _sizes[size], month: month);
    final step = size.floor();
    return DutyGridMetrics.lerp(of(step), of(size.ceil()), size - step);
  }

  double _height(Decor? decor) {
    final page = _pages.hasClients && _pages.position.haveDimensions
        ? _pages.page!
        : _pages.initialPage.toDouble();
    double heightAt(int page) {
      final month = _calendar.monthForPage(page);
      return _metrics(month, decor).heightOf(month) + _tapesOf(month, decor);
    }

    return lerpDouble(
      heightAt(page.floor()),
      heightAt(page.ceil()),
      page - page.floor(),
    )!;
  }

  void _startPinch(Offset between) {
    _size.stop();
    final months = context.findRenderObject()! as RenderBox;
    _pinch = _Pinch(
      size: _size.value,
      height: _height(null),
      at: (months.globalToLocal(between).dy / months.size.height).clamp(0, 1),
      page: Scrollable.maybeOf(context)?.position,
    );
  }

  /// The weeks grow as far as the fingers move apart. Moved together, they
  /// leave one name to a day.
  void _pinchTo(double ratio) {
    final start = _pinch!.size;
    final month = _calendar.currentDate;
    double heightAt(double size) => _metricsAt(size, month).weekHeight;
    final wanted = heightAt(start) * ratio;
    var size = start < 1 ? 0.0 : 1.0;
    while (size < _size.upperBound) {
      final low = heightAt(size);
      final high = heightAt(size + 1);
      if (wanted < high) {
        size += math.max<double>(0, (wanted - low) / (high - low));
        break;
      }
      size++;
    }
    _size.value = size;
  }

  void _endPinch() {
    final way = _size.value - _chosenSize;
    // Two fifths of the way to a size are meant for it.
    final steps = (way.abs() + .6).floor();
    final lines = _sizes[_chosenSize + (way < 0 ? -steps : steps)];
    if (lines == _store.nameLines.value) {
      unawaited(_settle());
    } else {
      unawaited(HapticFeedback.selectionClick());
      _store.saveNameLines(lines);
    }
  }

  /// Goes on to the size that is chosen.
  Future<void> _settle() async {
    if (MediaQuery.disableAnimationsOf(context)) {
      _size.value = _chosenSize.toDouble();
    } else {
      await _size.animateTo(
        _chosenSize.toDouble(),
        duration: const Duration(milliseconds: 320),
        curve: const Cubic(.32, .72, 0, 1),
      );
    }
    _pinch = null;
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final painting = _space.isPainting.value;
    // Read here, since the height follows it from outside of the pages.
    final isBesideFriend = friendBesideMe() != null;
    final decorating = DecorController.current;
    final decor = decorating != null && decorating.isShown
        ? decorating.decor
        : null;
    final canPinch =
        widget.room == null &&
        !painting &&
        !isBesideFriend &&
        !(decorating?.isOn.value ?? false);
    return AnimatedBuilder(
      animation: _shape,
      builder: (context, child) =>
          SizedBox(height: _height(decor), child: child),
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        // The size can be chosen in a sheet as well.
        excludeFromSemantics: true,
        gestures: {
          if (canPinch)
            PinchRecognizer:
                GestureRecognizerFactoryWithHandlers<PinchRecognizer>(
                  PinchRecognizer.new,
                  (recognizer) => recognizer
                    ..onStart = _startPinch
                    ..onUpdate = _pinchTo
                    ..onEnd = _endPinch,
                ),
        },
        child: ClipRect(
          clipper: const _PaperEdges(),
          clipBehavior: CalendarPaper.isUnder(context)
              ? Clip.hardEdge
              : Clip.none,
          child: PageView.builder(
            controller: _pages,
            physics: painting ? const NeverScrollableScrollPhysics() : null,
            clipBehavior: Clip.none,
            onPageChanged: _calendar.onPageChanged,
            itemBuilder: (context, page) {
              final month = _calendar.monthForPage(page);
              return OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: 0,
                maxHeight: double.infinity,
                child: AnimatedBuilder(
                  animation: _size,
                  builder: (context, _) => _Month(
                    key: ValueKey(month),
                    month: month,
                    metrics: _metrics(month, decor),
                    today: widget.today,
                    painting: painting,
                    decor: decor,
                    onDay: widget.onDay,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  });
}

/// How things were when two fingers came down on the months.
class _Pinch {
  _Pinch({
    required this.size,
    required this.height,
    required this.at,
    required this.page,
  }) : offset = page?.pixels ?? 0,
       farthest = page?.maxScrollExtent ?? 0;

  final double size;
  final double height;

  /// The place between the fingers, from 0 at the top of the months to 1 at
  /// their foot.
  final double at;

  /// The page the months are on, and how far it was and could be scrolled.
  final ScrollPosition? page;
  final double offset;
  final double farthest;

  /// Keeps the days between the fingers in their place as the months take on
  /// another [height].
  void hold(double height) {
    final page = this.page;
    if (page == null) return;
    final grown = height - this.height;
    final least = page.minScrollExtent;
    page.jumpTo(
      (offset + grown * at).clamp(least, math.max(least, farthest + grown)),
    );
  }
}

/// The months come and go at the sides of the paper. Above and below, what
/// stands on them may reach over.
class _PaperEdges extends CustomClipper<Rect> {
  const _PaperEdges();

  static const _over = 80.0;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    CalendarPaper.side,
    -_over,
    size.width - CalendarPaper.side,
    size.height + _over,
  );

  @override
  bool shouldReclip(_PaperEdges oldClipper) => false;
}

class _Month extends StatefulWidget {
  const _Month({
    super.key,
    required this.month,
    required this.metrics,
    required this.today,
    required this.painting,
    required this.decor,
    required this.onDay,
  });

  final DateTime month;
  final DutyGridMetrics metrics;
  final DateTime today;
  final bool painting;

  /// Null while it is not shown.
  final Decor? decor;
  final ValueChanged<DateTime> onDay;

  @override
  State<_Month> createState() => _MonthState();
}

class _MonthState extends State<_Month> {
  final _space = Get.find<DutySpaceController>();
  final _store = Get.find<DutyStore>();
  late final CustomCalendarController _entries = _space.openMonth(widget.month);

  @override
  void dispose() {
    _space.closeMonth(_entries);
    super.dispose();
  }

  /// The weeks with the room for their tapes, [width] across.
  DecorGrid _gridOf(double width, MonthDecor decor) {
    final metrics = widget.metrics;
    final weeks = <DecorWeek>[];
    var top = 0.0;
    for (final sunday in dutyWeeksOf(widget.month)) {
      weeks.add((sunday: sunday, top: top, height: metrics.weekHeight));
      top += metrics.weekHeight;
      if (decor.hasTape(sunday)) top += DecorGrid.tapeRoom * metrics.scale;
    }
    return DecorGrid(
      month: widget.month,
      width: width,
      weeks: weeks,
      // On the edge of the duties.
      foot: metrics.capsuleTop + 4 * metrics.scale,
      scale: metrics.scale,
      dateEnd: metrics.isWide
          ? DutyGridMetrics.dateLeft + metrics.dateWidth
          : null,
    );
  }

  /// Under the names of its days, or in their place where there are none.
  double _tapeTopOn(TapeAt at) {
    final metrics = widget.metrics;
    final first = at.start.weekday % 7;
    final marks = DutyWeekMarks.of(
      _entries.chips,
      weekStart: DutyRoster.dayAfter(at.start, -first),
      rows: math.max(1, metrics.lines),
    );
    return metrics.marksTop +
        marks.linesOver(first, first + at.tape.days - 1) * metrics.markStep +
        2 * metrics.scale;
  }

  @override
  Widget build(BuildContext context) {
    final decor = switch (widget.decor) {
      final decor? => MonthDecor(decor, widget.month),
      null => null,
    };
    final grid = Obx(
      () => DutyMonthGrid(
        month: widget.month,
        metrics: widget.metrics,
        roster: _store.roster.value,
        today: widget.today,
        chips: _entries.chips.toList(),
        entriesOn: _entries.entriesOn,
        selectedDay: _space.openedDay.value,
        isPainting: widget.painting,
        beside: widget.painting
            ? null
            : besideMeIn(widget.month, _store.roster.value),
        decor: decor,
        onDay: widget.painting ? _paint : widget.onDay,
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: CalendarPaper.marginOf(context),
      ),
      child: widget.painting
          ? _DutyBrush(
              month: widget.month,
              metrics: widget.metrics,
              child: grid,
            )
          : Stack(
              clipBehavior: Clip.none,
              children: [
                grid,
                if (decor != null)
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, constraints) => DecorLayer(
                        grid: _gridOf(constraints.maxWidth, decor),
                        poseOn: (day) =>
                            ItemPoses.onRoster(day, _store.roster.value),
                        tapeTopOn: _tapeTopOn,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  /// From a screen reader, which taps a day rather than touching the screen.
  void _paint(DateTime day) {
    if (_isIn(widget.month, day)) _space.paintDay(day);
  }
}

bool _isIn(DateTime month, DateTime day) =>
    day.year == month.year && day.month == month.month;

/// Turns touches on the month into strokes: every day the finger passes over
/// takes the duty of the brush, and gives it back as the finger returns.
class _DutyBrush extends StatefulWidget {
  const _DutyBrush({
    required this.month,
    required this.metrics,
    required this.child,
  });

  final DateTime month;
  final DutyGridMetrics metrics;
  final Widget child;

  @override
  State<_DutyBrush> createState() => _DutyBrushState();
}

class _DutyBrushState extends State<_DutyBrush> {
  final _space = Get.find<DutySpaceController>();

  /// Where the finger last was, null while none paints.
  Offset? _last;
  DateTime? _first;
  bool _swept = false;

  DateTime? _dayAt(Offset position) {
    final size = (context.findRenderObject()! as RenderBox).size;
    if (position.dx < 0 || position.dx >= size.width || position.dy < 0) {
      return null;
    }
    final weeks = dutyWeeksOf(widget.month);
    final week = position.dy ~/ widget.metrics.weekHeight;
    if (week >= weeks.length) return null;
    final day = DutyRoster.dayAfter(weeks[week], position.dx * 7 ~/ size.width);
    return _isIn(widget.month, day) ? day : null;
  }

  void _start(DragDownDetails details) {
    _last = details.localPosition;
    _first = _dayAt(details.localPosition);
    _swept = false;
  }

  void _move(DragUpdateDetails details) {
    final from = _last ?? details.localPosition;
    final to = details.localPosition;
    _last = to;
    // A quick finger skips days between two reports of where it is.
    final width = (context.findRenderObject()! as RenderBox).size.width;
    final steps = ((to - from).distance / (width / 21)).ceil();
    for (var step = 1; step <= steps; step++) {
      final day = _dayAt(Offset.lerp(from, to, step / steps)!);
      if (day == null || (!_swept && day == _first)) continue;
      if (!_swept) {
        _swept = true;
        if (_first case final first?) _space.sweepOver(first);
      }
      _space.sweepOver(day);
    }
  }

  void _end() {
    if (_last == null) return;
    if (_swept) {
      _space.endStroke();
    } else if (_first case final day?) {
      _space.paintDay(day);
    }
    _last = null;
    _first = null;
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    gestures: {
      EagerPanRecognizer:
          GestureRecognizerFactoryWithHandlers<EagerPanRecognizer>(
            EagerPanRecognizer.new,
            (recognizer) => recognizer
              ..onDown = _start
              ..onUpdate = _move
              ..onEnd = ((_) => _end())
              ..onCancel = _end,
          ),
    },
    child: widget.child,
  );
}
