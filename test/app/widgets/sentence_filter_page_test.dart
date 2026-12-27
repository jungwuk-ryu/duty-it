import 'dart:ui' show DisplayFeature, DisplayFeatureType, DisplayFeatureState;

import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:duty_it/app/widgets/sentence_filter_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final direction in TextDirection.values) {
    testWidgets('is all on one side of an off-center hinge in $direction', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const hinge = Rect.fromLTWH(350, 0, 24, 600);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: const MediaQueryData(
              size: Size(1200, 600),
              displayFeatures: [
                DisplayFeature(
                  bounds: hinge,
                  type: DisplayFeatureType.hinge,
                  state: DisplayFeatureState.postureHalfOpened,
                ),
              ],
            ),
            child: Directionality(
              textDirection: direction,
              child: DuoLayoutScope(
                data: const DuoLayoutData(isDuo: true, divisions: [hinge]),
                child: child!,
              ),
            ),
          ),
          home: const _Page(),
        ),
      );
      await tester.pumpAndSettle();
      final apply = tester.getRect(find.byType(AppNormalButton));
      if (direction == TextDirection.rtl) {
        expect(apply.left, greaterThanOrEqualTo(hinge.right));
        expect(apply.width, 688, reason: '720 to read in, less its margins');
      } else {
        expect(apply.right, lessThanOrEqualTo(hinge.left));
        expect(apply.width, 318);
      }
      expect(tester.getRect(find.byType(FilterSection)).width, apply.width);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a sentence need not say whom it is for', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: FilterSentence(what: [('1월에 열리는', true), ('행사', false)]),
      ),
    );
    expect(find.bySemanticsLabel('1월에 열리는 행사'), findsOneWidget);
    semantics.dispose();
  });
}

class _Page extends StatelessWidget {
  const _Page();

  @override
  Widget build(BuildContext context) => SentenceFilterPage(
    title: '행사 필터',
    question: '어떤 행사를 찾고 있나요?',
    sections: const [FilterSection(title: '주최', child: Text('고르기'))],
    sentence: const FilterSentence(what: [('모든 행사', false)]),
    applyButton: AppNormalButton(text: '행사 보기', onTap: () {}),
    resetButton: const FilterResetButton(onReset: null),
  );
}
