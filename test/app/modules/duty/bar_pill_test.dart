import 'package:duty_it/app/modules/duty/widgets/bar_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// A pill that says '오프라인 · 보낼 것 3', or '오프라인' for short, in [width].
  Future<void> pump(
    WidgetTester tester,
    double width, {
    double textScale = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Center(
          child: SizedBox(
            width: width,
            child: Center(
              child: BarPill(
                label: '오프라인 · 보낼 것 3, 자세히',
                text: const TextSpan(text: '오프라인 · 보낼 것 3'),
                shorter: const TextSpan(text: '오프라인'),
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('says it all where there is room', (tester) async {
    await pump(tester, 260);
    expect(find.text('오프라인 · 보낼 것 3'), findsOneWidget);
    // A little smaller is still read well.
    await pump(tester, 170);
    expect(find.text('오프라인 · 보낼 것 3'), findsOneWidget);
  });

  testWidgets('says less where that would come out too small', (tester) async {
    await pump(tester, 130);
    expect(find.text('오프라인'), findsOneWidget);
    await pump(tester, 260, textScale: 2);
    expect(find.text('오프라인'), findsOneWidget);
    expect(find.bySemanticsLabel('오프라인 · 보낼 것 3, 자세히'), findsOneWidget);
  });

  testWidgets('leaves out what nobody could read', (tester) async {
    await pump(tester, 80);
    expect(find.byType(Text), findsNothing);
  });
}
