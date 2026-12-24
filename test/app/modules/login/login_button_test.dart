import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/login/widgets/login_button.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/shown_text.dart';

void main() {
  Future<void> show(WidgetTester tester, {double textScale = 1}) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              LoginButton(
                providerName: 'Apple',
                iconPath: Assets.icons.appleWhite.path,
                buttonColor: Colors.black,
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('grows with larger text', (tester) async {
    await show(tester);
    expect(tester.getSize(find.byType(LoginButton)).height, 54);

    // Its label is cut neither below nor at its end.
    await show(tester, textScale: 3.12);
    expect(tester.getSize(find.byType(LoginButton)).height, greaterThan(75));
    final label = find.text('Apple로 계속하기');
    expect(drawnWhole(tester, label), isTrue);
    expect(
      tester
          .renderObject<RenderParagraph>(
            find.descendant(of: label, matching: find.byType(RichText)),
          )
          .didExceedMaxLines,
      isFalse,
    );
  });
}
