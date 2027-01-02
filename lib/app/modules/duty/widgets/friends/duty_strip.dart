import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';

/// Days in a line, each with what [cell] has for it, after a name.
class DutyStrip extends StatelessWidget {
  const DutyStrip({
    super.key,
    required this.days,
    required this.cell,
    this.name,
    this.nameWidth = 0,
  });

  final List<DateTime> days;
  final Widget Function(DateTime day) cell;
  final Widget? name;
  final double nameWidth;

  /// How many lines of [height] stand under one another before more are asked
  /// for: [usual] on a phone, and what a window that shows more at once has
  /// room for.
  static int linesIn(
    BuildContext context, {
    required int usual,
    required double height,
  }) {
    if (!AdaptiveLayout.isWideWindow(context)) return usual;
    // The rest is for what stands around them.
    final room = MediaQuery.sizeOf(context).height - 430;
    return math.max(usual, room ~/ height);
  }

  /// Wide enough for three Korean letters.
  static double nameWidthOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(48).clamp(48, 84);

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(width: nameWidth, child: name),
      for (final day in days) Expanded(child: cell(day)),
    ],
  );
}

/// A day's part of a column that runs through several [DutyStrip]s, one under
/// the other, and stands out from them when it [isMarked].
class StripColumn extends StatelessWidget {
  const StripColumn({
    super.key,
    required this.isMarked,
    this.isFirst = false,
    this.isLast = false,
    required this.child,
  });

  final bool isMarked;
  final bool isFirst;
  final bool isLast;
  final Widget child;

  static const _corner = Radius.circular(12);

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: isMarked ? DutyColors.of(context).okSurface : null,
      borderRadius: BorderRadius.vertical(
        top: isFirst ? _corner : Radius.zero,
        bottom: isLast ? _corner : Radius.zero,
      ),
    ),
    child: child,
  );
}

/// The name a [DutyStrip] starts with.
class StripName extends StatelessWidget {
  const StripName(this.name, {super.key, this.isStrong = false});

  final String name;
  final bool isStrong;

  @override
  Widget build(BuildContext context) => Text(
    name,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6),
    style: TextStyle(
      color: isStrong ? context.colors.text : context.colors.secondaryText,
      fontSize: 13,
      fontWeight: isStrong ? FontWeight.w700 : FontWeight.w600,
      letterSpacing: -.3,
      height: 1.3,
    ),
  );
}

/// The duty of a day in a [DutyStrip], a dash where it is not known.
class StripDuty extends StatelessWidget {
  const StripDuty(
    this.type, {
    super.key,
    this.height = 28,
    this.gap = 1.5,
    double? radius,
    this.isElsewhere = false,
  }) : radius = radius ?? height * .32;

  /// Fills a cell of a table.
  StripDuty.cell(
    DutyType? type,
    Size size, {
    Key? key,
    bool isElsewhere = false,
  }) : this(
         type,
         key: key,
         height: size.height - 4,
         gap: size.width < 24 ? .5 : 1,
         radius: math.min(size.height - 4, size.width) * .32,
         isElsewhere: isElsewhere,
       );

  final DutyType? type;
  final double height;

  /// On either side.
  final double gap;
  final double radius;

  /// It is done at another place than what stands around it: only its outline
  /// shows.
  final bool isElsewhere;

  @override
  Widget build(BuildContext context) {
    final type = this.type;
    return Container(
      height: height,
      margin: EdgeInsets.symmetric(horizontal: gap, vertical: 2),
      child: type == null
          ? Center(
              child: Text(
                '–',
                textScaler: TextScaler.noScaling,
                style: TextStyle(color: context.colors.muted, fontSize: 13),
              ),
            )
          : isElsewhere
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                border: Border.all(color: context.colors.border),
                borderRadius: BorderRadius.circular(radius),
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: DutyLetterText(
                    type,
                    size: height * .48,
                    color: context.colors.muted,
                  ),
                ),
              ),
            )
          : DutyFill(
              kind: type.kind,
              radius: radius,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: DutyLetterText(type, size: height * .48),
                ),
              ),
            ),
    );
  }
}

/// A day's number over its weekday, with today marked.
class StripDate extends StatelessWidget {
  const StripDate(
    this.day, {
    super.key,
    required this.today,
    this.size = 15,
    this.hasMonth = false,
  });

  final DateTime day;
  final DateTime today;
  final double size;

  /// Whether to say the month beside the day of the week.
  final bool hasMonth;

  static Color inkOf(BuildContext context, DateTime day) {
    final duty = DutyColors.of(context);
    if (day.weekday == DateTime.sunday || KoreanHolidays.isHoliday(day)) {
      return duty.sunday;
    }
    return day.weekday == DateTime.saturday
        ? duty.saturday
        : context.colors.text;
  }

  @override
  Widget build(BuildContext context) {
    final isToday = AppUtils.isSameDay(day, today);
    final ink = inkOf(context, day);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          constraints: BoxConstraints(minWidth: scaler.scale(size) * 1.6),
          padding: const EdgeInsets.symmetric(vertical: 2),
          decoration: isToday
              ? BoxDecoration(
                  color: AppColors.main,
                  borderRadius: BorderRadius.circular(size),
                )
              : null,
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              '${day.day}',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              textScaler: scaler,
              style: TextStyle(
                color: isToday ? AppColors.white : ink,
                fontSize: size,
                fontWeight: FontWeight.w700,
                letterSpacing: -.3,
                fontFeatures: const [FontFeature.tabularFigures()],
                height: 1.25,
              ),
            ),
          ),
        ),
        Text(
          [
            if (hasMonth) '${day.month}월',
            AppUtils.weekDay2Text(day.weekday),
          ].join(' '),
          textScaler: scaler,
          style: TextStyle(
            color: ink == context.colors.text ? context.colors.muted : ink,
            fontSize: size * (hasMonth ? .7 : .76),
            fontWeight: FontWeight.w600,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}
