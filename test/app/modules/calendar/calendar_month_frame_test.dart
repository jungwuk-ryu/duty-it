import 'package:duty_it/app/modules/calendar/models/calendar_month_frame.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<CalendarGridMetrics> measure(
    WidgetTester tester, {
    double textScale = 1,
  }) async {
    late CalendarGridMetrics metrics;
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Builder(
          builder: (context) {
            metrics = CalendarGridMetrics.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    return metrics;
  }

  testWidgets('a week has as many rows of marks as fit in its height', (
    tester,
  ) async {
    for (final textScale in [1.0, 1.5]) {
      final metrics = await measure(tester, textScale: textScale);
      for (var rows = 1; rows <= CalendarGridMetrics.maxRows; rows++) {
        expect(metrics.rowsFor(metrics.weekHeight(rows)), rows);
        expect(metrics.rowsFor(metrics.weekHeight(rows) - 1), rows - 1);
      }
    }
  });

  testWidgets('its weeks share the room, within what they can be read in', (
    tester,
  ) async {
    for (final textScale in [1.0, 2.0, 3.2]) {
      final metrics = await measure(tester, textScale: textScale);
      double heightIn(double room, {int? mostRows}) => CalendarMonthFrame(
        metrics: metrics,
        room: room,
        mostRows: mostRows,
      ).weekHeightIn(6);
      final two = metrics.weekHeight(2);
      final share = two + 1;
      expect(
        heightIn(6 * share, mostRows: 3),
        closeTo(share, .01),
        reason: '$textScale',
      );
      // However little room there is, a day can name what it has.
      expect(heightIn(10), metrics.weekHeight(1));
      expect(
        heightIn(5000),
        greaterThanOrEqualTo(CalendarGridMetrics.maxWeekHeight),
      );
      // What is under them can use the rest.
      expect(heightIn(5000, mostRows: 3), metrics.weekHeight(3));
    }
  });

  testWidgets('a page goes a little further down for a second mark a day', (
    tester,
  ) async {
    final metrics = await measure(tester);
    double heightIn(double share) =>
        CalendarMonthFrame(metrics: metrics, room: 5 * share).weekHeightIn(5);
    final two = metrics.weekHeight(2);
    expect(heightIn(two * .9), two);
    expect(heightIn(two * .8), closeTo(two * .8, .01));
    expect(metrics.rowsFor(heightIn(two * .8)), 1);
  });
}
