import 'package:duty_it/app/widgets/turning_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int page;

  Future<void> open(WidgetTester tester, {bool moves = true}) async {
    page = 5;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: !moves),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 400,
              child: StatefulBuilder(
                builder: (context, setState) => TurningPages(
                  page: page,
                  onTurn: (next) => setState(() => page = next),
                  builder: (context, each) => SingleChildScrollView(
                    child: SizedBox(
                      height: each * 40,
                      width: double.infinity,
                      child: Text('page $each'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double at(WidgetTester tester, int each) =>
      tester.getTopLeft(find.text('page $each')).dx;
  double height(WidgetTester tester) =>
      tester.getSize(find.byType(TurningPages)).height;

  testWidgets('the one beside it comes in under the finger', (tester) async {
    await open(tester);
    expect(height(tester), 200);
    final finger = await tester.startGesture(const Offset(300, 50));
    await finger.moveBy(const Offset(-20, 0));
    await finger.moveBy(const Offset(-180, 0));
    await tester.pump();
    final shift = at(tester, 5);
    expect(shift, lessThan(-150));
    expect(at(tester, 6), moreOrLessEquals(shift + 400));
    // Back the other way, the one before.
    await finger.moveBy(const Offset(300, 0));
    await tester.pump();
    expect(find.text('page 6'), findsNothing);
    expect(at(tester, 4), moreOrLessEquals(at(tester, 5) - 400));
    await finger.moveBy(const Offset(-300, 0));
    await tester.pump();

    await finger.up();
    await tester.pump();
    expect(page, 6);
    // It goes on from where it was let go, and grows on the way.
    expect(at(tester, 6), moreOrLessEquals(shift + 400, epsilon: 1));
    expect(height(tester), moreOrLessEquals(200, epsilon: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(height(tester), inExclusiveRange(200, 240));
    await tester.pumpAndSettle();
    expect(at(tester, 6), 0);
    expect(height(tester), 240);
    expect(find.text('page 5'), findsNothing);
  });

  testWidgets('goes back when it was hardly moved, or thrown back', (
    tester,
  ) async {
    await open(tester);
    await tester.drag(find.text('page 5'), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(page, 5);
    expect(at(tester, 5), 0);
    expect(find.text('page 6'), findsNothing);

    final finger = await tester.startGesture(const Offset(300, 50));
    await finger.moveBy(const Offset(-20, 0));
    await finger.moveBy(const Offset(-200, 0));
    for (var i = 0; i < 6; i++) {
      await finger.moveBy(
        const Offset(15, 0),
        timeStamp: Duration(milliseconds: 20 + i * 8),
      );
    }
    await finger.up(timeStamp: const Duration(milliseconds: 70));
    await tester.pumpAndSettle();
    expect(page, 5);
  });

  testWidgets('a flick turns it, and so does somebody else', (tester) async {
    await open(tester);
    await tester.fling(find.text('page 5'), const Offset(80, 0), 800);
    await tester.pumpAndSettle();
    expect(page, 4);
    expect(at(tester, 4), 0);
  });

  testWidgets('a touch leaves everything at rest', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('page 5'), warnIfMissed: false);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('turns at once for those who have motion turned off', (
    tester,
  ) async {
    await open(tester, moves: false);
    await tester.fling(find.text('page 5'), const Offset(-120, 0), 800);
    await tester.pump();
    expect(page, 6);
    expect(at(tester, 6), 0);
    expect(find.text('page 5'), findsNothing);
  });
}
