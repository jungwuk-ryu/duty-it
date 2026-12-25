import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/expandable_text.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _text =
    'BLS Provider와 ACLS Provider 자격증이 있으면 우대해요. '
    'ICU, NICU, SICU에서 일한 경력이 있으면 더 좋아요. '
    'EMR과 OCS를 다뤄 본 분을 찾아요.';

void main() {
  // The app's own font, whose letters are wider in bold.
  setUpAll(
    () =>
        (FontLoader(FontFamily.pretendard)
              ..addFont(rootBundle.load(Assets.fonts.pretendardRegular))
              ..addFont(rootBundle.load(Assets.fonts.pretendardBold)))
            .load(),
  );

  Future<bool> isCut(
    WidgetTester tester, {
    required double width,
    bool boldText = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(boldText: boldText),
          child: Scaffold(
            body: SizedBox(width: width, child: const ExpandableText(_text)),
          ),
        ),
      ),
    );
    return tester
        .renderObject<RenderParagraph>(find.text(_text, findRichText: true))
        .didExceedMaxLines;
  }

  testWidgets('a long text is cut until it is opened', (tester) async {
    expect(await isCut(tester, width: 240), isTrue);

    await tester.tap(find.text('더 보기'));
    await tester.pump();

    expect(await isCut(tester, width: 240), isFalse);
    expect(find.text('접기'), findsOneWidget);
  });

  testWidgets('no text is cut without a way to read on', (tester) async {
    // It takes three lines at this width, and a fourth in the phone's bold
    // text.
    expect(await isCut(tester, width: 310), isFalse);
    expect(find.text('더 보기'), findsNothing);

    expect(await isCut(tester, width: 310, boldText: true), isFalse);
  });
}
