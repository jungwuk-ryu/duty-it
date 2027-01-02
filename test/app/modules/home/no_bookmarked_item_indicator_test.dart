import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/home/widgets/no_bookmarked_item_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('says that nothing is kept in full, however large the text', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 780)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: NoBookmarkedItemIndicator()),
      ),
    );

    final text = tester.renderObject<RenderParagraph>(
      find.text('북마크한 행사 없음', findRichText: true),
    );
    expect(text.didExceedMaxLines, isFalse);
  });
}
