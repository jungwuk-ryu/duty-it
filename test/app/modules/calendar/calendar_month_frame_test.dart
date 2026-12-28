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

  testWidgets(
    'a month has as many rows of marks as fit, up to those it needs',
    (tester) async {
      final metrics = await measure(tester);
      final frame = CalendarMonthFrame(metrics: metrics, weeks: 5, head: 30);
      for (var rows = 1; rows <= CalendarGridMetrics.maxRows; rows++) {
        expect(frame.heightWith(rows), 30 + 5 * metrics.weekHeight(rows));
        expect(frame.rowsIn(frame.heightWith(rows)), rows);
        expect(frame.rowsIn(frame.heightWith(rows) - 1), rows - 1);
      }
      expect(frame.rowsIn(100), 0);
      final sparse = CalendarMonthFrame(
        metrics: metrics,
        weeks: 5,
        head: 30,
        mostRows: 2,
      );
      expect(sparse.rowsIn(2000), 2);
      expect(sparse.groundIn(2000, rows: 2), 0);
    },
  );

  testWidgets('one row of marks comes before the ground of a scene, more after '
      'it', (tester) async {
    final metrics = await measure(tester);
    final frame = CalendarMonthFrame(
      metrics: metrics,
      weeks: 5,
      head: 30,
      mostGround: 120,
    );
    // Room for the first row, and a little of the ground.
    final small = frame.heightWith(1) + 50;
    expect(frame.rowsIn(small), 1);
    expect(frame.groundIn(small, rows: 1), closeTo(50, .01));
    // Two rows would take from the ground.
    final larger = frame.heightWith(2) + 119;
    expect(frame.rowsIn(larger), 1);
    expect(frame.groundIn(larger, rows: 1), 120);
    expect(frame.rowsIn(frame.heightWith(2) + 120), 2);
    // Without room for any row, there may still be some for the ground.
    final compact = frame.heightWith(1) - 1;
    expect(frame.rowsIn(compact), 0);
    expect(
      frame.groundIn(compact, rows: 0),
      closeTo(compact - frame.heightWith(0), .01),
    );
    expect(frame.groundIn(100, rows: 0), 0);
  });

  testWidgets('its weeks share the room, within what they can be read in', (
    tester,
  ) async {
    for (final textScale in [1.0, 2.0, 3.2]) {
      final metrics = await measure(tester, textScale: textScale);
      final frame = CalendarMonthFrame(metrics: metrics, weeks: 6, head: 30);
      final room = 30 + 6 * (metrics.compactWeek + 1);
      expect(
        frame.weekHeightIn(room),
        closeTo(metrics.compactWeek + 1, .01),
        reason: '$textScale',
      );
      expect(frame.weekHeightIn(room, ground: 60), metrics.compactWeek);
      expect(frame.weekHeightIn(10), metrics.compactWeek);
      expect(
        frame.weekHeightIn(5000),
        greaterThanOrEqualTo(CalendarGridMetrics.maxWeekHeight),
      );
    }
  });
}
