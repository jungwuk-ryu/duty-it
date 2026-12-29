import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/decor/models/decor_grid.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// The weeks a month's page shows, from the Sunday its first day falls after.
List<DateTime> dutyWeeksOf(DateTime month) {
  final first = DateTime.utc(month.year, month.month);
  final lead = first.weekday % 7;
  final count = (lead + DutyRoster.daysIn(month) + 6) ~/ 7;
  return [
    for (var week = 0; week < count; week++)
      DutyRoster.dayAfter(first, week * 7 - lead),
  ];
}

/// The sizes of the roster's weeks. They grow with the text, as far as seven
/// columns leave room.
@immutable
class DutyGridMetrics {
  const DutyGridMetrics._({
    required this.scale,
    required this.lines,
    required this.capsuleTop,
    required this.capsuleHeight,
    required this.marksTop,
    required this.weekHeight,
    this.hasMarks = true,
  });

  factory DutyGridMetrics.of(
    BuildContext context, {
    required int lines,
    required DateTime month,
  }) => DutyGridMetrics._sized(
    context,
    lines,
    isSixWeeks: dutyWeeksOf(month).length > 5,
  );

  /// For duties alone, with nothing under them.
  factory DutyGridMetrics.dutiesOnly(BuildContext context, DateTime month) =>
      DutyGridMetrics._sized(context, 0, hasMarks: false);

  /// For one week on its own, which somebody without duties has as well.
  factory DutyGridMetrics.week(
    BuildContext context, {
    required int lines,
    required bool hasDuties,
  }) => DutyGridMetrics._sized(context, lines, hasDuties: hasDuties);

  /// A month over six weeks gives up a little of each, to stay on the screen.
  factory DutyGridMetrics._sized(
    BuildContext context,
    int lines, {
    bool isSixWeeks = false,
    bool hasMarks = true,
    bool hasDuties = true,
  }) {
    final scale = (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(
      1.0,
      maxScale,
    );
    double pick(double dots, double five, double six) =>
        (lines == 0
            ? dots
            : isSixWeeks
            ? six
            : five) *
        scale;
    final capsuleTop = pick(22, 20.5, 19);
    final marksTop = hasDuties ? pick(53, 49.5, 46.5) : capsuleTop + 3 * scale;
    return DutyGridMetrics._(
      scale: scale,
      lines: lines,
      capsuleTop: capsuleTop,
      capsuleHeight: hasDuties ? pick(28, 27, 26) : 0,
      marksTop: marksTop,
      weekHeight: switch (lines) {
        0 => (hasMarks ? 64 : 55) * scale,
        1 => pick(64, 66.5, 63.5),
        _ => marksTop + _markStep * scale * lines + 1,
      },
      hasMarks: hasMarks,
    );
  }

  /// On the way from [a] to [b], with as many names as there is room for so
  /// far.
  static DutyGridMetrics lerp(DutyGridMetrics a, DutyGridMetrics b, double t) {
    if (a == b || t == 0) return a;
    if (t == 1) return b;
    double between(double Function(DutyGridMetrics metrics) of) =>
        of(a) + (of(b) - of(a)) * t;
    final scale = between((metrics) => metrics.scale);
    final marksTop = between((metrics) => metrics.marksTop);
    final weekHeight = between((metrics) => metrics.weekHeight);
    final fitting =
        1 +
        (weekHeight - marksTop - _markHeight * scale) ~/ (_markStep * scale);
    return DutyGridMetrics._(
      scale: scale,
      lines: fitting.clamp(
        math.min(a.lines, b.lines),
        math.max(a.lines, b.lines),
      ),
      capsuleTop: between((metrics) => metrics.capsuleTop),
      capsuleHeight: between((metrics) => metrics.capsuleHeight),
      marksTop: marksTop,
      weekHeight: weekHeight,
      hasMarks: b.hasMarks,
    );
  }

  static const maxScale = 1.5;
  static const _markHeight = 15.0;
  static const _markStep = 18.0;

  final double scale;

  /// How many names fit under the duties; none leaves dots.
  final int lines;

  /// Whether there is room for names or dots at all.
  final bool hasMarks;

  final double capsuleTop;

  /// Nothing where there is no row for the duties.
  final double capsuleHeight;
  final double marksTop;
  final double weekHeight;

  double get dateHeight => 18 * scale;
  double get markHeight => _markHeight * scale;
  double get markStep => _markStep * scale;
  bool get hasDuties => capsuleHeight > 0;

  double heightOf(DateTime month) => dutyWeeksOf(month).length * weekHeight;

  @override
  bool operator ==(Object other) =>
      other is DutyGridMetrics &&
      other.scale == scale &&
      other.lines == lines &&
      other.capsuleTop == capsuleTop &&
      other.capsuleHeight == capsuleHeight &&
      other.marksTop == marksTop &&
      other.weekHeight == weekHeight &&
      other.hasMarks == hasMarks;

  @override
  int get hashCode => Object.hash(
    scale,
    lines,
    capsuleTop,
    capsuleHeight,
    marksTop,
    weekHeight,
    hasMarks,
  );
}

/// What to look at in a month that is not in the roster yet.
class DutyPreview {
  const DutyPreview({this.openDays = const {}, this.before = const {}});

  /// The days somebody has to say something about.
  final Set<DateTime> openDays;

  /// The duty each day has now that is about to get another.
  final Map<DateTime, DutyType> before;
}

/// Somebody else's days, to stand under mine.
class DutyBeside {
  const DutyBeside({
    required this.name,
    required this.typeOn,
    required this.sharedOff,
  });

  final String name;

  /// What they do on a day, or null where that is not known.
  final DutyType? Function(DateTime day) typeOn;

  /// The days both of us have off.
  final Set<DateTime> sharedOff;
}

/// Something about to be put in, over the days from [first] to [last].
typedef DutyAddition = ({DateTime first, DateTime last, String name});

/// One month of the roster. Days alike run together in one capsule, and what
/// else a day holds is written under its duty.
class DutyMonthGrid extends StatelessWidget {
  const DutyMonthGrid({
    super.key,
    required this.month,
    required this.metrics,
    required this.roster,
    required this.today,
    required this.chips,
    required this.entriesOn,
    required this.onDay,
    this.selectedDay,
    this.isPainting = false,
    this.preview,
    this.sharedOff,
    this.beside,
    this.decor,
  }) : week = null,
       addition = null;

  /// The week from the Sunday [week] alone, whatever months its days are in.
  /// The last line of names is that of the [addition].
  const DutyMonthGrid.week(
    DateTime this.week, {
    super.key,
    required this.metrics,
    required this.roster,
    required this.today,
    required this.chips,
    required this.entriesOn,
    required this.onDay,
    required DutyAddition this.addition,
  }) : month = week,
       selectedDay = null,
       isPainting = false,
       preview = null,
       sharedOff = null,
       beside = null,
       decor = null;

  final DateTime month;
  final DateTime? week;
  final DutyGridMetrics metrics;
  final DutyRoster roster;
  final DateTime today;

  /// What the calendar marks besides duties.
  final List<CalendarChip> chips;
  final List<CalendarEntry> Function(DateTime day) entriesOn;
  final ValueChanged<DateTime> onDay;

  /// The day whose sheet is open.
  final DateTime? selectedDay;

  /// Duties land with a small bounce while they are painted.
  final bool isPainting;

  /// For a [roster] that is only about to be like this. What follows from it,
  /// such as a rest that is too short, is not of interest yet.
  final DutyPreview? preview;

  /// For somebody else's [roster]: the days they have off together with me,
  /// each with a ring. How short their rests are is nobody else's business.
  final Set<DateTime>? sharedOff;

  /// Takes the line under the duties, where the names of a day would be. Those
  /// become a dot beside the date.
  final DutyBeside? beside;

  /// What lies on the month, which the weeks leave room for.
  final MonthDecor? decor;

  /// What the days have a line around for.
  final DutyAddition? addition;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final start in switch (week) {
        final week? => [week],
        null => dutyWeeksOf(month),
      })
        _Week(grid: this, start: start),
    ],
  );
}

class _Week extends StatelessWidget {
  const _Week({required this.grid, required this.start});

  final DutyMonthGrid grid;

  /// Its Sunday.
  final DateTime start;

  static const _inset = 3.0;
  static const _radius = 14.0;

  bool _inMonth(DateTime day) =>
      grid.week != null ||
      day.month == grid.month.month && day.year == grid.month.year;

  @override
  Widget build(BuildContext context) {
    final metrics = grid.metrics;
    final days = [for (var i = 0; i < 7; i++) DutyRoster.dayAfter(start, i)];
    final hasTape = grid.decor?.hasTape(start) ?? false;
    return Container(
      height: metrics.weekHeight,
      margin: EdgeInsets.only(
        bottom: hasTape ? DecorGrid.tapeRoom * metrics.scale : 0,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth / 7;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              ..._capsules(days, width),
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final day in days)
                    Expanded(
                      child: _Day(grid: grid, day: day, inMonth: _inMonth(day)),
                    ),
                ],
              ),
              if (grid.beside case final beside?)
                ..._beside(context, beside, days, width)
              else if (metrics.lines > 0)
                ..._marks(context, days, width),
              if (grid.addition case final addition?)
                ..._addition(addition, width),
              if (grid.preview == null && grid.sharedOff == null)
                ..._restPills(context, days, width),
            ],
          );
        },
      ),
    );
  }

  /// One capsule for days in a row with the same duty.
  Iterable<Widget> _capsules(List<DateTime> days, double width) sync* {
    final metrics = grid.metrics;
    var i = 0;
    while (i < 7) {
      final type = grid.roster.typeOn(days[i]);
      if (type == null) {
        i++;
        continue;
      }
      final inMonth = _inMonth(days[i]);
      var last = i;
      while (last < 6 &&
          grid.roster.typeOn(days[last + 1])?.id == type.id &&
          _inMonth(days[last + 1]) == inMonth) {
        last++;
      }
      yield Positioned(
        left: i * width + _inset,
        width: (last - i + 1) * width - _inset * 2,
        top: metrics.capsuleTop,
        height: metrics.capsuleHeight,
        child: Opacity(
          opacity: inMonth ? 1 : .38,
          child: DutyFill(
            kind: type.kind,
            radius: math.min(
              _radius * metrics.scale,
              metrics.capsuleHeight / 2,
            ),
          ),
        ),
      );
      i = last + 1;
    }
  }

  /// The other person's work in runs on their color, and a bare letter where
  /// they are off: nothing at all is a day nobody knows of.
  Iterable<Widget> _beside(
    BuildContext context,
    DutyBeside beside,
    List<DateTime> days,
    double width,
  ) sync* {
    final metrics = grid.metrics;
    final (light, dark) = FriendFace.toneOf(beside.name);
    final canvas = context.colors.canvas;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ground = Color.lerp(canvas, light, isDark ? .38 : .2)!;
    final ink = isDark ? Color.lerp(light, Colors.white, .62)! : dark;
    var i = 0;
    while (i < 7) {
      final type = beside.typeOn(days[i]);
      if (type == null) {
        i++;
        continue;
      }
      final inMonth = _inMonth(days[i]);
      var last = i;
      while (!type.isOff &&
          last < 6 &&
          beside.typeOn(days[last + 1])?.id == type.id &&
          _inMonth(days[last + 1]) == inMonth) {
        last++;
      }
      yield Positioned(
        left: i * width,
        width: (last - i + 1) * width,
        top: metrics.marksTop,
        height: metrics.markHeight,
        child: ExcludeSemantics(
          child: IgnorePointer(
            child: Opacity(
              opacity: inMonth ? 1 : .38,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!type.isOff)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: _inset + 1,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: ground,
                          borderRadius: BorderRadius.circular(
                            metrics.markHeight / 2,
                          ),
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      for (var column = i; column <= last; column++)
                        Expanded(
                          child: Center(
                            child: Text(
                              type.letter,
                              maxLines: 1,
                              textScaler: TextScaler.linear(metrics.scale),
                              style: TextStyle(
                                color: type.isOff ? context.colors.muted : ink,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      i = last + 1;
    }
  }

  Iterable<Widget> _marks(
    BuildContext context,
    List<DateTime> days,
    double width,
  ) sync* {
    final metrics = grid.metrics;
    final first = days.indexWhere(_inMonth);
    final marks = DutyWeekMarks.of(
      grid.chips,
      weekStart: start,
      rows: metrics.lines - (grid.addition == null ? 0 : 1),
      firstColumn: first,
      lastColumn: days.lastIndexWhere(_inMonth),
    );
    final signs = [for (final day in days) _signsOf(day)];
    final seated = List.filled(7, false);
    for (final (row, line) in marks.rows.indexed) {
      final isLast = row == marks.rows.length - 1;
      for (final mark in line) {
        final single = mark.first == mark.last;
        if (row == 0) {
          for (var c = mark.first; c <= mark.last; c++) {
            seated[c] = true;
          }
        }
        yield Positioned(
          left: mark.first * width + (mark.fromBefore ? 0 : 2),
          width:
              (mark.last - mark.first + 1) * width -
              (mark.fromBefore ? 0 : 2) -
              (mark.goesOn ? 0 : 2),
          top: metrics.marksTop + row * metrics.markStep,
          height: metrics.markHeight,
          child: _Name(
            mark: mark,
            scale: metrics.scale,
            isPast: mark.chip.lastDay.isBefore(grid.today),
            signs: row == 0 && !mark.fromBefore ? signs[mark.first] : const [],
            more: isLast && single ? marks.hidden[mark.first] : 0,
          ),
        );
        // Over a run of days each says how many it leaves out.
        if (isLast && !single) {
          for (var c = mark.first; c <= mark.last; c++) {
            if (marks.hidden[c] == 0) continue;
            yield Positioned(
              left: c * width,
              width: width - 3 * metrics.scale,
              top: metrics.marksTop + row * metrics.markStep,
              height: metrics.markHeight,
              child: Align(
                alignment: Alignment.centerRight,
                child: _HiddenCount(marks.hidden[c], scale: metrics.scale),
              ),
            );
          }
        }
      }
    }
    for (final (column, own) in signs.indexed) {
      if (own.isEmpty || seated[column]) continue;
      yield Positioned(
        left: column * width,
        width: width,
        top: metrics.marksTop,
        height: metrics.markHeight,
        child: ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 3,
            children: own,
          ),
        ),
      );
    }
  }

  /// The new name below the others, and a line around its days. Both move
  /// along as it is given another day.
  Iterable<Widget> _addition(DutyAddition addition, double width) sync* {
    final metrics = grid.metrics;
    final (:first, :last, :name) = addition;
    final from = first.difference(start).inDays;
    final to = last.difference(start).inDays;
    if (to < 0 || from > 6) return;
    final mark = (
      chip: CalendarChip(
        type: CalendarEntryType.device,
        label: name,
        firstDay: first,
        lastDay: last,
        time: first,
      ),
      first: math.max(0, from),
      last: math.min(6, to),
      fromBefore: from < 0,
      goesOn: to > 6,
    );
    // It runs out of the week where it does not begin or end in it.
    final left = mark.first * width - (mark.fromBefore ? _radius * 2 : 0);
    final right = (mark.last + 1) * width + (mark.goesOn ? _radius * 2 : 0);
    const duration = Duration(milliseconds: 240);
    yield AnimatedPositioned(
      duration: duration,
      curve: Curves.easeOutCubic,
      left: left,
      width: right - left,
      top: 0,
      bottom: 0,
      child: const _Rim(),
    );
    yield AnimatedPositioned(
      duration: duration,
      curve: Curves.easeOutCubic,
      left: mark.first * width + (mark.fromBefore ? 0 : 4),
      width:
          (mark.last - mark.first + 1) * width -
          (mark.fromBefore ? 0 : 4) -
          (mark.goesOn ? 0 : 4),
      top: metrics.marksTop + (metrics.lines - 1) * metrics.markStep,
      height: metrics.markHeight,
      child: IgnorePointer(
        child: _Name(
          mark: mark,
          scale: metrics.scale,
          isPast: false,
          isNew: true,
          signs: const [],
          more: 0,
        ),
      ),
    );
  }

  List<Widget> _signsOf(DateTime day) => _inMonth(day)
      ? _Signs.of(grid.roster, day, size: 10 * grid.metrics.scale)
      : const [];

  /// How short a rest is, on the line between the two duties.
  Iterable<Widget> _restPills(
    BuildContext context,
    List<DateTime> days,
    double width,
  ) sync* {
    final metrics = grid.metrics;
    for (final (column, day) in days.indexed) {
      final gap = grid.roster.shortRests[day];
      if (gap == null || !_inMonth(day)) continue;
      const reach = 40.0;
      yield Positioned(
        // At the start of a week it stays on the screen.
        left: math.max(column * width - reach, -10),
        width: reach * 2,
        top: metrics.capsuleTop,
        height: metrics.capsuleHeight,
        child: Align(
          alignment: column == 0 ? Alignment.centerLeft : Alignment.center,
          child: _RestPill(gap, scale: metrics.scale),
        ),
      );
    }
  }
}

/// The small signs of a day beside its names: a wish for the day off, and
/// having been called in.
class _Signs {
  static List<Widget> of(
    DutyRoster roster,
    DateTime day, {
    required double size,
  }) {
    final type = roster.typeOn(day);
    return [
      // Once the roster is out, only a wish that came true.
      if (roster.wishes.contains(day) && (type == null || type.isOff))
        Builder(
          builder: (context) => Icon(
            Icons.favorite_rounded,
            size: size,
            color: context.colors.accent,
          ),
        ),
      if (roster.callOutsOn(day).isNotEmpty && !type!.countsWholeStandby)
        Builder(
          builder: (context) => Icon(
            Icons.call_rounded,
            size: size,
            color: context.colors.secondaryText,
          ),
        ),
    ];
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.grid, required this.day, required this.inMonth});

  final DutyMonthGrid grid;
  final DateTime day;
  final bool inMonth;

  @override
  Widget build(BuildContext context) {
    final metrics = grid.metrics;
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final type = grid.roster.typeOn(day);
    final isToday = day == grid.today;
    final isSharedOff = _isSharedOff;
    final red = day.weekday == DateTime.sunday || KoreanHolidays.isHoliday(day);
    final dateColor = isToday
        ? AppColors.white
        : !inMonth
        ? colors.muted
        : red
        ? duty.sunday
        : day.weekday == DateTime.saturday
        ? duty.saturday
        : colors.secondaryText;
    final hasItem = grid.decor?.hasItem(day) ?? false;
    final date = Container(
      height: metrics.dateHeight,
      constraints: BoxConstraints(minWidth: 22 * metrics.scale),
      padding: EdgeInsets.symmetric(horizontal: 4 * metrics.scale),
      decoration: isToday
          ? BoxDecoration(
              color: AppColors.main,
              borderRadius: BorderRadius.circular(metrics.dateHeight / 2),
            )
          : null,
      child: Center(
        widthFactor: 1,
        child: Text(
          '${day.day}',
          textScaler: TextScaler.linear(metrics.scale),
          style: TextStyle(
            color: dateColor,
            fontSize: 12,
            fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
            height: 1.2,
          ),
        ),
      ),
    );
    final letter = type == null
        ? null
        : Opacity(
            opacity: inMonth ? 1 : .38,
            child: Center(
              child: _Landing(
                key: ValueKey(type.id),
                bounces: grid.isPainting,
                child: DutyLetterText(type, size: 16 * metrics.scale),
              ),
            ),
          );
    return Semantics(
      button: true,
      selected:
          day == grid.selectedDay ||
          switch (grid.addition) {
            (:final first, :final last, name: _) =>
              !day.isBefore(first) && !day.isAfter(last),
            null => false,
          },
      label: _spoken(type, isToday: isToday),
      onTap: () => grid.onDay(day),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => grid.onDay(day),
        child: Stack(
          children: [
            Positioned(
              top: 2.5,
              // Makes way for what stands beside it: on the last day there is
              // less room, and today is wider than its number.
              left: 0,
              right: !hasItem
                  ? 0
                  : day.weekday == DateTime.saturday
                  ? 10
                  : isToday
                  ? 6
                  : 0,
              child: Center(child: date),
            ),
            if (grid.beside != null && inMonth)
              if (_entries.firstOrNull case final entry?)
                Positioned(
                  top: 2.5,
                  left: 0,
                  right: 0,
                  height: metrics.dateHeight,
                  child: Center(
                    child: Transform.translate(
                      offset: Offset(-17 * metrics.scale, 0),
                      child: _Dot(colors.toneInk(entry.type.tone)),
                    ),
                  ),
                ),
            Positioned(
              top: metrics.capsuleTop,
              left: 0,
              right: 0,
              height: metrics.capsuleHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (type == null && inMonth && metrics.hasDuties)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: CustomPaint(
                        painter: DashedOutlinePainter(
                          color: duty.outline,
                          radius: metrics.capsuleHeight / 2,
                        ),
                      ),
                    ),
                  if (inMonth && grid.roster.isRecovery(day))
                    _RecoveryTail(radius: metrics.capsuleHeight / 2),
                  ?letter,
                  if (inMonth) ..._previewSigns(context, type),
                ],
              ),
            ),
            if (metrics.lines == 0 && metrics.hasMarks && inMonth)
              Positioned(
                top: metrics.marksTop,
                left: 0,
                right: 0,
                height: 8 * metrics.scale,
                child: _dots(context),
              ),
            if (day == grid.selectedDay || isSharedOff)
              Positioned.fill(
                child: _Rim(color: day == grid.selectedDay ? null : duty.ok),
              ),
          ],
        ),
      ),
    );
  }

  bool get _isSharedOff =>
      (grid.sharedOff ?? grid.beside?.sharedOff)?.contains(day) ?? false;

  Iterable<CalendarEntry> get _entries =>
      grid.entriesOn(day).where((entry) => !entry.isOngoingOn(day));

  /// A question on a day somebody has to look at, and a dot on one that gets
  /// another duty.
  Iterable<Widget> _previewSigns(BuildContext context, DutyType? type) sync* {
    final preview = grid.preview;
    if (preview == null) return;
    final scale = grid.metrics.scale;
    final duty = DutyColors.of(context);
    if (preview.openDays.contains(day)) {
      yield Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: type == null ? duty.warnSurface : null,
            border: Border.all(color: duty.warn, width: 2),
            borderRadius: BorderRadius.circular(grid.metrics.capsuleHeight / 2),
          ),
          child: type != null
              ? null
              : Center(
                  child: Text(
                    '?',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: duty.warnSurfaceInk,
                      fontSize: 16 * scale,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                ),
        ),
      );
    } else if (preview.before.containsKey(day)) {
      yield Align(
        alignment: Alignment.topRight,
        child: Container(
          width: 9 * scale,
          height: 9 * scale,
          margin: const EdgeInsets.only(right: 4),
          decoration: BoxDecoration(
            color: AppColors.main,
            shape: BoxShape.circle,
            // Its own edge, on whichever duty it lies.
            boxShadow: [
              BoxShadow(color: context.colors.canvas, spreadRadius: 1.5),
            ],
          ),
        ),
      );
    }
  }

  Widget _dots(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 3,
      children: [
        for (final tone in _entries.map((e) => e.type.tone).take(4))
          _Dot(colors.toneInk(tone)),
        ..._Signs.of(grid.roster, day, size: 9 * grid.metrics.scale),
      ],
    );
  }

  /// Everything the cell shows, in words.
  String _spoken(DutyType? type, {required bool isToday}) {
    final roster = grid.roster;
    final gap = roster.shortRests[day];
    final called = roster.callOutsOn(day).length;
    final wished = roster.wishes.contains(day);
    return [
      [DutyWords.dateWithWeekday(day), ?KoreanHolidays.nameOf(day)].join(' '),
      if (isToday) '오늘',
      if (type == null)
        ?(grid.metrics.hasDuties ? '근무 없음' : null)
      else if (type.kind == DutyKind.unknown)
        '${type.letter}, 아직 모르는 근무'
      else
        [
          type.name,
          if (type.isShift && type.hasTimes)
            '${DutyWords.clock(type.startMinute!)}부터',
        ].join(' '),
      if (grid.preview?.openDays.contains(day) ?? false) '확인 필요',
      if (grid.preview?.before[day] case final before?) '지금은 ${before.name}',
      if (called > 0 && !type!.countsWholeStandby) '불려 나감 $called번',
      if (roster.isRecovery(day)) '나이트 회복일',
      if (grid.beside case final beside?)
        '${beside.name}님 ${beside.typeOn(day)?.name ?? '근무는 아직 몰라요'}',
      if (_isSharedOff) '같이 쉬는 날',
      if (gap != null && grid.preview == null && grid.sharedOff == null)
        '앞 근무와 휴식 ${DutyWords.length(gap.rest.inMinutes)}',
      if (wished)
        type == null
            ? '희망 오프 신청'
            : type.isOff
            ? '희망 오프 반영'
            : '희망 오프 미반영',
      if (inMonth)
        for (final entry in grid.entriesOn(day))
          if (!entry.isOngoingOn(day)) '${entry.type.label} ${entry.title}',
      ...?grid.decor?.spokenOn(day),
    ].join(', ');
  }
}

/// The line around days that are open or were picked.
class _Rim extends StatelessWidget {
  const _Rim({this.color});

  /// That of the text without one.
  final Color? color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Padding(
      padding: const EdgeInsets.all(1),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: color ?? context.colors.text, width: 2),
          borderRadius: BorderRadius.circular(15),
        ),
      ),
    ),
  );
}

/// Stands for something a day holds.
class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 5,
    height: 5,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// A night's sleep reaching into the day off after it.
class _RecoveryTail extends StatelessWidget {
  const _RecoveryTail({required this.radius});

  final double radius;

  @override
  Widget build(BuildContext context) {
    final night = DutyColors.of(context).night;
    return Padding(
      padding: const EdgeInsets.only(left: _Week._inset),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: .5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.horizontal(
              left: Radius.circular(radius),
            ),
            gradient: LinearGradient(
              colors: [
                night.bottom,
                night.top.withValues(alpha: .7),
                night.top.withValues(alpha: 0),
              ],
              stops: const [0, .45, 1],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets a letter that was just painted land with a small bounce.
class _Landing extends StatelessWidget {
  const _Landing({super.key, required this.bounces, required this.child});

  final bool bounces;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!bounces || MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder(
      tween: Tween(begin: .55, end: 1.0),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: child,
    );
  }
}

class _RestPill extends StatelessWidget {
  const _RestPill(this.gap, {required this.scale});

  final RestGap gap;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final colors = DutyColors.of(context);
    final afterNights = gap.reason == ShortRest.afterNights;
    final ink = afterNights ? colors.alarmInk : colors.warnInk;
    // The days stay as wide with larger text; without its sign the number
    // still leaves the letters on both sides to read.
    final hasSign = scale < 1.2;
    return ExcludeSemantics(
      child: Container(
        height: 18 * scale,
        padding: EdgeInsets.fromLTRB(
          (hasSign ? 3 : 4) * scale,
          0,
          5 * scale,
          0,
        ),
        decoration: BoxDecoration(
          color: afterNights ? colors.alarm : colors.warn,
          borderRadius: BorderRadius.circular(9 * scale),
          // Its own edge, over whichever duties it lies on.
          boxShadow: [BoxShadow(color: context.colors.canvas, spreadRadius: 2)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasSign) Icon(Icons.bolt_rounded, size: 12 * scale, color: ink),
            Text(
              '${gap.rest.inHours}h',
              textScaler: TextScaler.linear(scale),
              style: TextStyle(
                color: ink,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The name of an entry under the duties, on the color of its kind.
class _Name extends StatelessWidget {
  const _Name({
    required this.mark,
    required this.scale,
    required this.isPast,
    required this.signs,
    required this.more,
    this.isNew = false,
  });

  final DutyWeekMark mark;
  final double scale;
  final bool isPast;

  /// Not in the calendar yet.
  final bool isNew;
  final List<Widget> signs;

  /// How many entries of the same day it stands in front of.
  final int more;

  static const _stripe = 2.5;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tone = mark.chip.type.tone;
    final ink = colors.toneInk(tone);
    final style = TextStyle(
      fontFamily: FontFamily.pretendard,
      color: isNew
          ? AppColors.white
          : isPast
          ? colors.toneQuiet(tone)
          : colors.toneText(tone),
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: -.45,
      height: 1.2,
    );
    final scaler = TextScaler.linear(scale);
    const radius = Radius.circular(4.5);
    final icons = [
      if (tone == CalendarTone.deadline)
        Icon(Icons.flag_rounded, size: 9 * scale, color: ink),
      ...signs,
    ];
    final iconsWidth =
        (icons.length - signs.length) * 9 * scale + signs.length * 10 * scale;
    double widthOf(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textScaler: scaler,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final count = more > 0
        ? Padding(
            padding: const EdgeInsets.only(left: 1, right: 2),
            child: Text(
              '+$more',
              textScaler: scaler,
              style: style.copyWith(color: colors.toneQuiet(tone)),
            ),
          )
        : null;
    final countWidth = more > 0 ? widthOf('+$more') + 3 : 0;
    return ExcludeSemantics(
      child: Opacity(
        opacity: isPast ? .72 : 1,
        child: ClipRRect(
          borderRadius: BorderRadius.horizontal(
            left: mark.fromBefore ? Radius.zero : radius,
            right: mark.goesOn ? Radius.zero : radius,
          ),
          child: ColoredBox(
            color: isNew ? AppColors.main : colors.toneFill(tone),
            child: Row(
              children: [
                if (!mark.fromBefore && !isNew)
                  SizedBox(
                    width: _stripe,
                    height: double.infinity,
                    child: ColoredBox(color: ink),
                  ),
                const SizedBox(width: 2),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final room =
                          constraints.maxWidth - iconsWidth - countWidth;
                      // No room for a letter: the rest shrinks to fit.
                      if (room < 8 * scale) {
                        return FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(children: [...icons, ?count]),
                        );
                      }
                      return Row(
                        children: [
                          ...icons,
                          Expanded(
                            child: Text(
                              shortenToFit(
                                mark.chip.label,
                                (text) => widthOf(text) <= room,
                              ),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.clip,
                              textScaler: scaler,
                              style: style,
                            ),
                          ),
                          ?count,
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// As wide as its number, which on a busy day has two digits.
class _HiddenCount extends StatelessWidget {
  const _HiddenCount(this.count, {required this.scale});

  final int count;
  final double scale;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      padding: EdgeInsets.symmetric(horizontal: 2 * scale),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          '+$count',
          maxLines: 1,
          softWrap: false,
          textScaler: TextScaler.linear(scale),
          style: TextStyle(
            color: context.colors.secondaryText,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
      ),
    ),
  );
}
