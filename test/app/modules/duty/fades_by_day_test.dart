import 'dart:ui' as ui;

import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/fades_by_day.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';

void main() {
  tearDown(closeDutySpace);

  /// How much there is to be seen of it along its middle, in steps of a tenth
  /// of a day.
  Future<List<double>> seen(WidgetTester tester, List<double> opacities) async {
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          child: SizedBox(
            width: opacities.length * 100,
            height: 10,
            child: FadesByDay(
              opacities: opacities,
              child: const ColoredBox(color: Color(0xFF000000)),
            ),
          ),
        ),
      ),
    );
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary),
    );
    return (await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return [
        for (var x = 5; x < image.width; x += 10)
          bytes.getUint8((5 * image.width + x) * 4 + 3) / 255,
      ];
    }))!;
  }

  testWidgets('changes softly from one day to the next', (tester) async {
    final shown = await seen(tester, [.4, .4, 1]);
    expect(shown.take(18), everyElement(closeTo(.4, .01)));
    expect(shown.skip(22), everyElement(closeTo(1, .01)));
    for (var i = 1; i < shown.length; i++) {
      expect(shown[i], greaterThanOrEqualTo(shown[i - 1]));
    }
  });

  testWidgets('is as faint throughout as all of its days', (tester) async {
    expect(await seen(tester, [.4, .4]), everyElement(closeTo(.4, .01)));
    expect(find.byType(ShaderMask), findsNothing);
  });

  testWidgets('the nights go on in one piece from a month into the next', (
    tester,
  ) async {
    await pumpDutyPage(
      tester,
      Builder(
        builder: (context) => DutyMonthGrid(
          month: DateTime.utc(2027),
          metrics: DutyGridMetrics.dutiesOnly(context, DateTime.utc(2027)),
          roster: dutyRoster('2026-12-27', 'D D O N N N O'),
          today: dutyDate('2027-01-02'),
          chips: const [],
          entriesOn: (_) => const [],
          onDay: (_) {},
        ),
      ),
    );
    final runs = find.byType(DutyFill);
    expect(runs, findsNWidgets(4));
    final day = tester.getSize(find.byType(DutyMonthGrid)).width / 7;
    final nights = tester.getRect(runs.at(2));
    expect(nights.left, closeTo(3 * day, 4));
    expect(nights.right, closeTo(6 * day, 4));
  });
}
