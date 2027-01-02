import 'dart:math' as math;

import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:flutter/material.dart';

/// A calendar at the left of a wide window, with everything else going by
/// beside it.
class CalendarBeside extends StatelessWidget {
  const CalendarBeside({
    super.key,
    required this.bar,
    required this.calendarScroll,
    required this.calendar,
    required this.scroll,
    required this.column,
    this.isCovered = false,
    this.split,
  });

  /// On top of both.
  final Widget bar;

  /// The calendar scrolls only where the window is too low for it.
  final ScrollController calendarScroll;

  /// The calendar as a sliver, over so much that something else takes at the
  /// foot of the window.
  final Widget Function(BuildContext context, double bottom) calendar;
  final ScrollController scroll;

  /// The slivers beside it.
  final List<Widget> column;

  /// Whether tools stand where the column does.
  final bool isCovered;

  /// How wide the calendar is and how far the column is from it, where that is
  /// not a [SheetColumn].
  final ({double calendar, double gap})? split;

  /// The two on both sides of a fold, null where there is none or it leaves
  /// too little beside it.
  static ({double calendar, double gap})? aroundFold(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sides = layout.besideFold;
    if (sides == null) return null;
    final scale = math.max(
      1.0,
      MediaQuery.textScalerOf(context).scale(14) / 14,
    );
    return sides.left >= 292 * scale && sides.right - 12 >= 264 * scale
        ? (calendar: sides.left, gap: layout.verticalFold!.width + 12)
        : null;
  }

  /// Between the bar on top and the calendar.
  static const _top = 6.0;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final top = DuitTopAppBarSliver.extentOf(context);
    // Makes room for the tools as they come up.
    final month = TweenAnimationBuilder<double>(
      tween: Tween(end: padding.bottom),
      duration: DuoMotion.durationOf(context),
      curve: DuoMotion.curve,
      builder: (context, bottom, _) => CustomScrollView(
        controller: calendarScroll,
        slivers: [
          SliverPadding(padding: EdgeInsets.only(top: top + _top)),
          calendar(context, bottom),
          SliverPadding(padding: EdgeInsets.only(bottom: bottom)),
        ],
      ),
    );
    final rest = CustomScrollView(
      controller: scroll,
      slivers: [
        // For its blur over what goes by. The bar itself spans the page.
        const DuitTopAppBarSliver(child: SizedBox.shrink()),
        ...column,
      ],
    );
    return Stack(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: switch (split) {
            (:final calendar, :final gap) => [
              SizedBox(width: calendar, child: month),
              SizedBox(width: gap),
              Expanded(child: rest),
            ],
            null => [
              Expanded(child: month),
              SizedBox(
                width: SheetColumn.width,
                child: SheetColumn(isCovered: isCovered, child: rest),
              ),
            ],
          },
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, padding.top, 16, 0),
            child: bar,
          ),
        ),
      ],
    );
  }
}
