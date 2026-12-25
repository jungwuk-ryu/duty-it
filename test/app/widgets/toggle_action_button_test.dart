import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/toggle_action_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<Size> heightAt(WidgetTester tester, double textScale) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ToggleActionButton(
              on: false,
              busy: false,
              icon: Icons.bookmark_border_rounded,
              onIcon: Icons.bookmark_rounded,
              label: '북마크',
              onLabel: '북마크함',
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester.getSize(find.byType(ToggleActionButton));
  }

  testWidgets('a toggle button grows with its text', (tester) async {
    expect((await heightAt(tester, 1)).height, 50);

    final button = await heightAt(tester, 3);

    final label = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(ToggleActionButton),
        matching: find.text('북마크', findRichText: true),
      ),
    );
    expect(label.size.height, label.textSize.height);
    expect(button.height, greaterThan(label.textSize.height));
  });
}
