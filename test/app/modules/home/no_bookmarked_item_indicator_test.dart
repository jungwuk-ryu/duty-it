import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/home/widgets/no_bookmarked_item_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('says how to add a bookmark in full, however large the text', (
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
      find.textContaining('북마크를 추가해보세요.', findRichText: true),
    );
    expect(text.didExceedMaxLines, isFalse);
  });
}
