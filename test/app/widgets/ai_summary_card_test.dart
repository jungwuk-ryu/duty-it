import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/ai_summary_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('says that AI wrote it, however large the text', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: AiSummaryCard(body: Text('요약'))),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('AI로 정리했어요')).right, lessThan(320));
  });
}
