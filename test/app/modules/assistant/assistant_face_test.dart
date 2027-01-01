import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Widget child, {
    bool isStill = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: isStill),
        child: Center(child: child),
      ),
    ),
  );

  Matrix4 headOf(WidgetTester tester) => tester
      .widget<Transform>(
        find.descendant(
          of: find.byType(AssistantFace),
          matching: find.byType(Transform),
        ),
      )
      .transform;

  testWidgets('tilts its head while it works', (tester) async {
    await show(tester, const AssistantFace(motion: FaceMotion.thinking));
    final before = headOf(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(headOf(tester), isNot(before));
    expect(tester.getSize(find.byType(AssistantFace)), const Size.square(30));
  });

  testWidgets('holds still where it should', (tester) async {
    for (final (face, isStill) in const [
      (AssistantFace(motion: FaceMotion.still, halo: true), false),
      (AssistantFace(motion: FaceMotion.thinking, halo: true), true),
    ]) {
      await show(tester, face, isStill: isStill);
      // Would never settle if it moved.
      await tester.pumpAndSettle();
      expect(headOf(tester), Matrix4.identity());
    }
  });

  testWidgets('gives way when it is touched, and comes back', (tester) async {
    await show(tester, const AssistantGreeter());
    await tester.pumpAndSettle();
    final before = tester.getRect(find.byType(Image));
    await tester.tap(find.byType(AssistantGreeter));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    expect(tester.getRect(find.byType(Image)).height, lessThan(before.height));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(Image)).height,
      moreOrLessEquals(before.height, epsilon: .01),
    );
  });
}
