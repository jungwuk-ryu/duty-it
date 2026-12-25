import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/home/widgets/home_tab_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/shown_text.dart';

void main() {
  testWidgets('a tab button says whether it is the one shown', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Row(
            children: [
              Expanded(
                child: HomeTabButton(
                  isSelected: true,
                  onTap: () {},
                  title: '행사',
                ),
              ),
              Expanded(
                child: HomeTabButton(
                  isSelected: false,
                  onTap: () => taps++,
                  title: '봉사',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final semantics = tester.ensureSemantics();

    expect(
      tester.getSemantics(find.text('행사')),
      isSemantics(
        label: '행사',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('봉사')),
      isSemantics(
        label: '봉사',
        isButton: true,
        isSelected: false,
        hasSelectedState: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    await tester.tap(find.text('봉사'));
    expect(taps, 1);
    semantics.dispose();
  });

  testWidgets('a tab button grows with larger text', (tester) async {
    Future<void> show() => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Row(
            children: [
              Expanded(
                child: HomeTabButton(
                  isSelected: true,
                  onTap: () {},
                  title: '행사',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await show();
    expect(tester.getSize(find.byType(HomeTabButton)).height, 38);

    tester.platformDispatcher.textScaleFactorTestValue = 3.12;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show();
    await tester.pumpAndSettle();
    expect(drawnWhole(tester, find.text('행사')), isTrue);
  });
}
