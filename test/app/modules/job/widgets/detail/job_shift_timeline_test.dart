import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_shift_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const shifts = [
    JobShift('데이', 7 * 60, 15 * 60),
    JobShift('이브닝', 15 * 60, 23 * 60),
    JobShift('나이트', 23 * 60, 31 * 60),
  ];
  const colors = AppPalette.light;

  Future<void> pump(
    WidgetTester tester, {
    List<JobShift> of = shifts,
    double above = 0,
    bool still = false,
  }) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(height: above),
                JobShiftTimeline(shifts: of),
                const SizedBox(height: 900),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The track under the [index]th shift, with the shift's bar on it.
  Finder bar(int index) => find
      .descendant(
        of: find.byType(JobShiftTimeline),
        matching: find.byType(CustomPaint),
      )
      .at(index);

  /// A bar in [color], from one hour to another if they are given. The clock
  /// runs 25 hours over 400px here, from six to seven the next day.
  PaintPattern paintsShift(Color color, {int? from, int? to}) =>
      paints..something((method, arguments) {
        if (method != #drawRRect) return false;
        final bar = arguments[0] as RRect;
        final paint = arguments[1] as Paint;
        return paint.color.toARGB32() == color.toARGB32() &&
            (from == null || (bar.left - (from - 6) * 16).abs() < .01) &&
            (to == null || (bar.right - (to - 6) * 16).abs() < .01);
      });

  testWidgets('shifts hand over to one another on one clock', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();

    expect(bar(0), paintsShift(colors.shiftDay, from: 7, to: 15));
    expect(bar(1), paintsShift(colors.shiftEvening, from: 15, to: 23));
    expect(bar(2), paintsShift(colors.shiftNight, from: 23, to: 31));
    expect(find.text('07:00 – 15:00'), findsOneWidget);
    expect(find.text('낮 12시'), findsOneWidget);
    expect(find.text('밤 12시'), findsOneWidget);
  });

  testWidgets('the bars wait until they are seen', (tester) async {
    await pump(tester, above: 700);
    await tester.pumpAndSettle();
    expect(bar(0), isNot(paintsShift(colors.shiftDay)));

    await tester.drag(find.byType(Scrollable), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(bar(0), paintsShift(colors.shiftDay));
  });

  testWidgets('the bars are there at once without animations', (tester) async {
    await pump(tester, above: 700, still: true);
    expect(bar(2), paintsShift(colors.shiftNight));
  });

  testWidgets('hours without a name are the time at work', (tester) async {
    await pump(tester, of: const [JobShift('', 9 * 60, 18 * 60)]);
    await tester.pumpAndSettle();
    expect(find.text('출퇴근'), findsOneWidget);
    expect(find.text('09:00 – 18:00'), findsOneWidget);
  });

  testWidgets('a shift of a whole day says when it ends', (tester) async {
    await pump(tester, of: const [JobShift('', 9 * 60, 33 * 60)]);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('출퇴근, 오전 9시부터 다음 날 오전 9시까지'), findsOneWidget);
  });
}
