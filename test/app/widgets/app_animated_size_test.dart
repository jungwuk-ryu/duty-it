import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int ends;

  setUp(() => ends = 0);

  Future<void> pump(
    WidgetTester tester, {
    required double height,
    bool reduced = false,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Align(
        alignment: Alignment.topCenter,
        child: AppAnimatedSize(
          duration: const Duration(milliseconds: 200),
          onEnd: () => ends++,
          child: SizedBox(width: 100, height: height),
        ),
      ),
    ),
  );

  double height(WidgetTester tester) =>
      tester.getSize(find.byType(AppAnimatedSize)).height;

  testWidgets('grows, and says when it is done', (tester) async {
    await pump(tester, height: 10);
    await pump(tester, height: 110);
    await tester.pump(const Duration(milliseconds: 60));
    expect(height(tester), allOf(greaterThan(10), lessThan(110)));
    expect(ends, 0);
    await tester.pumpAndSettle();
    expect(height(tester), 110);
    expect(ends, 1);
  });

  testWidgets('changes at once without motion', (tester) async {
    await pump(tester, height: 10, reduced: true);
    await pump(tester, height: 110, reduced: true);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 5));
    }
    expect(tester.takeException(), isNull);
    expect(height(tester), 110);
    expect(ends, 1);
  });
}
