import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:duty_it/app/modules/duty/widgets/fades_by_day.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// The names of a week, each over its days, for a stack seven times as wide as
/// [width]. The last line says how many more a day has, also where the line
/// itself is free: a day with something on is never to look like one without.
Iterable<Widget> nameLines(
  DutyWeekMarks marks, {
  required double width,
  required double top,
  required double step,
  required double height,
  required DateTime today,
  double? fontSize,
  double scale = 1,
  bool isWide = false,
  bool hidesNames = false,

  /// What stands before the first name of each day.
  List<List<Widget>> signs = const [],
}) sync* {
  for (final (row, line) in marks.rows.indexed) {
    final isLast = row == marks.rows.length - 1;
    for (final mark in line) {
      final single = mark.first == mark.last;
      final left = mark.first * width + (mark.fromBefore ? 0 : 2);
      // The first of its days that says how many more it has.
      final counted = [
        if (isLast && !single)
          for (var day = mark.first; day <= mark.last; day++)
            if (marks.hidden[day] > 0) day,
      ].firstOrNull;
      yield Positioned(
        left: left,
        width: (mark.last + 1) * width - left - (mark.goesOn ? 0 : 2),
        top: top + row * step,
        height: height,
        child: DutyNameBand(
          mark: mark,
          height: height,
          fontSize: fontSize,
          scale: scale,
          isWide: isWide,
          isPast: mark.chip.lastDay.isBefore(today),
          hidesName: hidesNames,
          signs: [
            if (row == 0 && !mark.fromBefore)
              ...?signs.elementAtOrNull(mark.first),
          ],
          more: isLast && single ? marks.hidden[mark.first] : 0,
          clear: counted == null
              ? double.infinity
              : (counted + 1) * width -
                    left -
                    _HiddenCount.margin * scale -
                    _HiddenCount.widthOf(marks.hidden[counted], scale),
        ),
      );
    }
    if (!isLast) continue;
    for (final (column, count) in marks.hidden.indexed) {
      if (count == 0) continue;
      final above = line
          .where((mark) => mark.first <= column && column <= mark.last)
          .firstOrNull;
      // A name of one day says it itself, and a hidden one says no more.
      if (above != null && (hidesNames || above.first == above.last)) continue;
      yield Positioned(
        left: column * width,
        width: width - _HiddenCount.margin * scale,
        top: top + row * step,
        height: height,
        child: Align(
          alignment: Alignment.centerRight,
          child: _HiddenCount(count, scale: scale, isOverName: above != null),
        ),
      );
    }
  }
}

/// A friend's days: their work in runs on their color, and a bare letter where
/// they are off. Nothing at all is a day nobody knows of.
Iterable<Widget> friendLine(
  BuildContext context, {
  required String name,
  required List<DateTime> days,
  required DutyType? Function(DateTime day) typeOn,
  required double width,
  required double top,
  required double height,
  required double fontSize,
  double scale = 1,
  required double Function(DateTime day) opacityOn,
}) sync* {
  final (light, dark) = FriendFace.toneOf(name);
  final colors = context.colors;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final ground = Color.lerp(colors.canvas, light, isDark ? .38 : .2)!;
  final ink = isDark ? Color.lerp(light, Colors.white, .62)! : dark;
  var i = 0;
  while (i < days.length) {
    final type = typeOn(days[i]);
    if (type == null) {
      i++;
      continue;
    }
    var last = i;
    while (!type.isOff &&
        last + 1 < days.length &&
        typeOn(days[last + 1])?.id == type.id) {
      last++;
    }
    yield Positioned(
      left: i * width,
      width: (last - i + 1) * width,
      top: top,
      height: height,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: FadesByDay(
            opacities: [
              for (var column = i; column <= last; column++)
                opacityOn(days[column]),
            ],
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (!type.isOff)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: ground,
                        borderRadius: BorderRadius.circular(height / 2),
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
                            textScaler: TextScaler.linear(scale),
                            style: TextStyle(
                              color: type.isOff ? colors.muted : ink,
                              fontSize: fontSize,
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

/// The name of an entry under the duties, on the color of its kind.
class DutyNameBand extends StatelessWidget {
  const DutyNameBand({
    super.key,
    required this.mark,
    required this.height,
    this.fontSize,
    this.scale = 1,
    this.isWide = false,
    this.isPast = false,
    this.isNew = false,
    this.hidesName = false,
    this.signs = const [],
    this.more = 0,
    this.clear = double.infinity,
  });

  final DutyWeekMark mark;
  final double height;

  /// That of the calendar without one.
  final double? fontSize;
  final double scale;
  final bool isWide;
  final bool isPast;

  /// Not in the calendar yet.
  final bool isNew;

  /// Something is there, and that is all it says.
  final bool hidesName;
  final List<Widget> signs;

  /// How many entries of the same day it stands in front of.
  final int more;

  /// How far it goes before something else lies on it, which would cut the name
  /// off in the middle of a letter.
  final double clear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tone = switch (mark.chip.type.tone) {
      // Who knows the colors would learn from this one that they apply for a
      // job.
      CalendarTone.application when hidesName => CalendarTone.neutral,
      final tone => tone,
    };
    final ink = colors.toneInk(tone);
    final style = TextStyle(
      fontFamily: FontFamily.pretendard,
      color: isNew
          ? AppColors.white
          : isPast
          ? colors.toneQuiet(tone)
          : colors.toneText(tone),
      fontSize:
          fontSize ?? (isWide ? math.min(12, height / scale / 1.3) : 10.5),
      fontWeight: FontWeight.w700,
      letterSpacing: isWide ? -.36 : -.45,
      height: 1.2,
    );
    final scaler = TextScaler.linear(scale);
    final radius = Radius.circular(isWide ? 5.5 : 4.5);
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

    final bar = mark.fromBefore || isNew ? 0.0 : (isWide ? 3.0 : 2.5);
    final gap = isWide ? 3.0 : 2.0;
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
                if (bar > 0)
                  SizedBox(
                    width: bar,
                    height: double.infinity,
                    child: ColoredBox(color: ink),
                  ),
                SizedBox(width: gap),
                if (!hidesName)
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final room =
                            math.min(constraints.maxWidth, clear - bar - gap) -
                            iconsWidth -
                            countWidth;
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
  const _HiddenCount(
    this.count, {
    required this.scale,
    required this.isOverName,
  });

  /// Between it and the end of its day.
  static const margin = 3.0;

  final int count;
  final double scale;
  final bool isOverName;

  /// How wide it is at the most.
  static double widthOf(int count, double scale) =>
      (4 + ('$count'.length + 1) * 6.5) * scale;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      padding: EdgeInsets.symmetric(horizontal: 2 * scale),
      decoration: isOverName
          ? BoxDecoration(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(4),
            )
          : null,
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
