import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    int chosen, {
    ValueChanged<int>? onTap,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: ChoiceRow(
          label: '고르기',
          margin: 20,
          children: [
            for (var i = 0; i < 20; i++)
              ChoiceTag(
                label: '선택지 $i',
                isOn: i == chosen,
                onTap: () => onTap?.call(i),
              ),
          ],
        ),
      ),
    ),
  );

  double scrolled(WidgetTester tester) =>
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

  bool isInSight(WidgetTester tester, int index) {
    final rect = tester.getRect(find.text('선택지 $index'));
    return rect.left >= 0 && rect.right <= 800;
  }

  testWidgets('opens with what is chosen in sight', (tester) async {
    await show(tester, 12);
    await tester.pump();
    expect(isInSight(tester, 12), isTrue);
  });

  testWidgets('goes to what something else chose', (tester) async {
    await show(tester, 0);
    await tester.pump();
    expect(scrolled(tester), 0);
    await show(tester, 15);
    await tester.pumpAndSettle();
    expect(isInSight(tester, 15), isTrue);
    await show(tester, 1);
    await tester.pumpAndSettle();
    expect(isInSight(tester, 1), isTrue);
  });

  testWidgets('stays where a finger chose', (tester) async {
    var chosen = 0;
    await show(tester, chosen, onTap: (index) => chosen = index);
    await tester.pump();
    await tester.tap(find.text('선택지 3'));
    await show(tester, chosen);
    await tester.pumpAndSettle();
    expect(chosen, 3);
    expect(scrolled(tester), 0);
  });
}
