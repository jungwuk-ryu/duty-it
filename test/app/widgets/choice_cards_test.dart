import 'package:duty_it/app/widgets/choice_cards.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/shown_text.dart';

void main() {
  const phones = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });

  Future<List<int>> show(
    WidgetTester tester, {
    required bool isExclusive,
  }) async {
    final taps = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChoiceCards<int>(
            isExclusive: isExclusive,
            choices: const [
              Choice(value: 0, title: '걷기', note: '서른 걸음'),
              Choice(value: 1, title: '불 켜기', icon: Icons.lightbulb_outline),
              Choice(value: 2, title: '한 문제'),
            ],
            picked: const {1},
            onTap: taps.add,
          ),
        ),
      ),
    );
    return taps;
  }

  testWidgets('hold any number of kinds', (tester) async {
    final taps = await show(tester, isExclusive: false);
    expect(
      tester.getSemantics(find.text('불 켜기')),
      isSemantics(
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        isInMutuallyExclusiveGroup: false,
      ),
    );
    expect(
      tester.getSemantics(find.text('걷기')),
      isSemantics(hasSelectedState: true, isSelected: false),
    );
    await tester.tap(findText('서른 걸음'));
    await tester.tap(find.byIcon(Icons.lightbulb_outline));
    expect(taps, [0, 1]);
  }, variant: phones);

  testWidgets('hold one of many where only one can be', (tester) async {
    await show(tester, isExclusive: true);
    final isApple = defaultTargetPlatform == TargetPlatform.iOS;
    for (final (title, isPicked) in [('불 켜기', true), ('한 문제', false)]) {
      expect(
        tester.getSemantics(find.text(title)),
        isSemantics(
          isInMutuallyExclusiveGroup: true,
          hasCheckedState: true,
          isChecked: isPicked,
          hasSelectedState: isApple,
          isSelected: isApple && isPicked,
        ),
      );
    }
  }, variant: phones);
}
