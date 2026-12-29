import 'package:duty_it/app/modules/duty/widgets/card_columns.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    List<double> heights, {
    double width = 700,
    double textScale = 1,
    double leftShare = .5,
    Key? of,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: width,
          child: SingleChildScrollView(
            child: CardColumns(
              key: of,
              leftShare: leftShare,
              children: [
                for (final (index, height) in heights.indexed)
                  SizedBox(key: ValueKey(index), height: height),
              ],
            ),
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

  testWidgets('stays in its column while anything grows', (tester) async {
    await pump(tester, [200, 100, 60]);
    final all = tester.getRect(find.byType(CardColumns));
    expect(rect(tester, 2).left, all.right - 360);
    // By its height the third would have its place on the left now.
    await pump(tester, [200, 400, 60]);
    expect(rect(tester, 2).topLeft, Offset(all.right - 360, all.top + 400));
    // Another one that comes has all of them placed anew, and so do cards of
    // something else.
    await pump(tester, [200, 400, 60, 30]);
    expect(rect(tester, 2).topLeft, Offset(all.left, all.top + 200));
    await pump(tester, [200, 400, 300, 30]);
    expect(rect(tester, 3).topLeft, Offset(all.left, all.top + 500));
    await pump(tester, [200, 400, 300, 30], of: const ValueKey('others'));
    expect(rect(tester, 3).topLeft, Offset(all.right - 360, all.top + 400));
  });

  testWidgets('stands below each other without room for two', (tester) async {
    await pump(tester, [200, 100], width: 618);
    expect(rect(tester, 1).width, 618);
    expect(rect(tester, 1).top, rect(tester, 0).bottom);
    await pump(tester, [200, 100], width: 620);
    expect(rect(tester, 1).width, 320);
    expect(rect(tester, 1).top, rect(tester, 0).top);
    // Large letters ask for more of it.
    await pump(tester, [200, 100], textScale: 1.2);
    expect(rect(tester, 1).width, 700);
  });

  testWidgets('shares the width as it is told', (tester) async {
    await pump(tester, [200, 100], width: 780, leftShare: .4);
    expect(rect(tester, 0).width, 320);
    expect(rect(tester, 1).width, 480);
    // The narrower one is what counts.
    await pump(tester, [200, 100], width: 770, leftShare: .4);
    expect(rect(tester, 0).width, 770);
  });

  testWidgets('is read out card by card', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 700,
            child: SingleChildScrollView(
              child: CardColumns(
                children: [
                  for (final (card, lines) in const [(1, 4), (2, 2), (3, 2)])
                    Column(
                      children: [
                        for (var line = 1; line <= lines; line++)
                          Semantics(
                            container: true,
                            child: SizedBox(
                              height: 40,
                              width: 300,
                              child: Text('$card-$line'),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.semantics
          .simulatedAccessibilityTraversal()
          .map((node) => node.label)
          .where((label) => label.isNotEmpty),
      ['1-1', '1-2', '1-3', '1-4', '2-1', '2-2', '3-1', '3-2'],
    );
    handle.dispose();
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
