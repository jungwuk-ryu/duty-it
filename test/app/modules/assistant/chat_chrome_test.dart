import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/assistant/widgets/chat_chrome.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/shown_text.dart';

import '../../../helpers/glass.dart';

void main() {
  testWidgets('a note is checked only when it confirms what was done', (
    tester,
  ) async {
    final host = GlobalKey<ChatToastHostState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: ChatToastHost(key: host)),
        ),
      ),
    );

    // The server's own words for a failure name none of the usual ones.
    host.currentState!.show('인증이 필요합니다');
    await tester.pumpAndSettle();
    expect(find.text('인증이 필요합니다'), findsOneWidget);
    expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNothing);

    host.currentState!.show('북마크에 저장했어요', done: true);
    await tester.pumpAndSettle();
    expect(find.text('북마크에 저장했어요'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byIcon(Icons.info_outline_rounded), findsNothing);

    // Let the note go, so no timer outlives the test.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('북마크에 저장했어요'), findsNothing);
  });

  testWidgets("a note's button is in the app's font", (tester) async {
    final host = GlobalKey<ChatToastHostState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(child: ChatToastHost(key: host)),
        ),
      ),
    );

    host.currentState!.show('기억했어요', action: '보기', onAction: () {});
    await tester.pumpAndSettle();
    expect(fontOf(tester, find.text('보기')), FontFamily.pretendard);

    await tester.tap(find.text('보기'));
    await tester.pumpAndSettle();
  });

  testWidgets('the way down comes and goes without turning gray', (
    tester,
  ) async {
    Widget button({required bool visible}) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: ScrollDownButton(visible: visible, onPressed: () {}),
        ),
      ),
    );
    await tester.pumpWidget(button(visible: false));
    for (final visible in [true, false]) {
      await tester.pumpWidget(button(visible: visible));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        expectNoGrayGlass(tester);
      }
    }
    await tester.pumpAndSettle();
    expect(find.byType(DuitGlass), findsNothing);
  });

  testWidgets('assistive technology can press the way down', (tester) async {
    final semantics = tester.ensureSemantics();
    var pressed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ScrollDownButton(visible: true, onPressed: () => pressed++),
          ),
        ),
      ),
    );

    tester.semantics.tap(find.semantics.byLabel('맨 아래로'));

    expect(pressed, 1);
    semantics.dispose();
  });
}
