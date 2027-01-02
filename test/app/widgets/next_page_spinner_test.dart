import 'package:duty_it/app/widgets/next_page_spinner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, {required int count}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                for (var i = 0; i < count; i++)
                  SizedBox(height: 100, child: Text('공고 $i')),
                const NextPageSpinner(),
              ],
            ),
          ),
        ),
      );

  testWidgets('rests until somebody scrolls down to it', (tester) async {
    // Just below the screen, where it is built already.
    await show(tester, count: 6);
    await tester.pumpAndSettle();
    final spinner = find.byType(NextPageSpinner, skipOffstage: false);
    expect(spinner, findsOneWidget);
    expect(tester.getTopLeft(spinner).dy, 600);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.drag(find.byType(ListView), const Offset(0, -60));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.hasRunningAnimations, isTrue);

    await tester.drag(find.byType(ListView), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('turns where the list ends on the screen', (tester) async {
    await show(tester, count: 6);
    await show(tester, count: 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);
  });
}
