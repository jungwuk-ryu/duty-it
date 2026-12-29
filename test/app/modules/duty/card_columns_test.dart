import 'package:duty_it/app/modules/duty/widgets/card_columns.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, List<double> heights) =>
      tester.pumpWidget(
        Center(
          child: SizedBox(
            width: 700,
            child: SingleChildScrollView(
              child: CardColumns(
                children: [
                  for (final (index, height) in heights.indexed)
                    SizedBox(key: ValueKey(index), height: height),
                ],
              ),
            ),
          ),
        ),
      );

  Rect rect(WidgetTester tester, int card) =>
      tester.getRect(find.byKey(ValueKey(card)));

  testWidgets('puts each card into the shorter column', (tester) async {
    await pump(tester, [200, 100, 60, 80]);
    final all = tester.getRect(find.byType(CardColumns));
    // Each brings its own room at the sides, so the two overlap by it.
    expect(rect(tester, 0), Rect.fromLTWH(all.left, all.top, 360, 200));
    expect(rect(tester, 1), Rect.fromLTWH(all.right - 360, all.top, 360, 100));
    expect(rect(tester, 2).topLeft, Offset(all.right - 360, all.top + 100));
    expect(rect(tester, 3).topLeft, Offset(all.right - 360, all.top + 160));
    expect(all.height, 240);
  });

  testWidgets('leaves out those with nothing to show', (tester) async {
    await pump(tester, [0, 120, 0, 90]);
    final all = tester.getRect(find.byType(CardColumns));
    expect(rect(tester, 1).left, all.left);
    expect(rect(tester, 3).right, all.right);
    expect(rect(tester, 3).top, all.top);
    expect(all.height, 120);
  });

  testWidgets('gives a single one all of the room', (tester) async {
    await pump(tester, [0, 120, 0]);
    final all = tester.getRect(find.byType(CardColumns));
    expect(rect(tester, 1), all);
    // Another one takes half of it again, and leaves it when it goes.
    await pump(tester, [50, 120, 0]);
    expect(rect(tester, 0).width, 360);
    expect(rect(tester, 1).width, 360);
    await pump(tester, [0, 120, 0]);
    expect(rect(tester, 1).width, 700);
    await pump(tester, [0, 0, 0]);
    expect(tester.getRect(find.byType(CardColumns)).height, 0);
  });

  testWidgets('can be touched where it is drawn', (tester) async {
    var touched = -1;
    await tester.pumpWidget(
      Center(
        child: SizedBox(
          width: 700,
          child: SingleChildScrollView(
            child: CardColumns(
              children: [
                for (var index = 0; index < 3; index++)
                  GestureDetector(
                    key: ValueKey(index),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => touched = index,
                    child: SizedBox(height: 100.0 + index * 10),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    for (var index = 0; index < 3; index++) {
      final Rect(:center, :bottom) = rect(tester, index);
      await tester.tapAt(Offset(center.dx, bottom - 2));
      expect(touched, index);
    }
  });
}
