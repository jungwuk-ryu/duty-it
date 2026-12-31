import 'dart:ui' show lerpDouble;

import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// The months of a calendar, one to a page. The height follows the month that
/// comes in, so that what is below never jumps.
class MonthPages extends StatelessWidget {
  const MonthPages({
    super.key,
    required this.pages,
    required this.heightOf,
    required this.builder,
    this.shape,
    this.physics,
  });

  /// From [CalendarViewController.openPages].
  final PageController pages;
  final double Function(DateTime month) heightOf;
  final Widget Function(BuildContext context, DateTime month) builder;

  /// What else than the page changes how high the months are.
  final Listenable? shape;
  final ScrollPhysics? physics;

  /// The height between that of two months while one page goes over into the
  /// other.
  static double heightIn(
    PageController pages,
    double Function(DateTime month) heightOf,
  ) {
    final calendar = Get.find<CalendarViewController>();
    final page = pages.hasClients && pages.position.haveDimensions
        ? pages.page!
        : pages.initialPage.toDouble();
    double heightAt(int page) => heightOf(calendar.monthForPage(page));
    return lerpDouble(
      heightAt(page.floor()),
      heightAt(page.ceil()),
      page - page.floor(),
    )!;
  }

  @override
  Widget build(BuildContext context) {
    final calendar = Get.find<CalendarViewController>();
    return AnimatedBuilder(
      animation: Listenable.merge([pages, shape]),
      builder: (context, child) =>
          SizedBox(height: heightIn(pages, heightOf), child: child),
      child: ClipRect(
        clipper: PaperEdges(isUnder: CalendarPaper.isUnder(context)),
        child: PageView.builder(
          controller: pages,
          physics: physics,
          clipBehavior: Clip.none,
          onPageChanged: calendar.onPageChanged,
          itemBuilder: (context, page) => OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: 0,
            maxHeight: double.infinity,
            child: builder(context, calendar.monthForPage(page)),
          ),
        ),
      ),
    );
  }
}
