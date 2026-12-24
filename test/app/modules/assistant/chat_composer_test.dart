import 'package:duty_it/app/modules/assistant/widgets/chat_composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late TextEditingController controller;
  late FocusNode focus;
  late List<String> sent;
  late int stopped;
  late bool accepts;

  setUp(() {
    controller = TextEditingController();
    focus = FocusNode();
    sent = [];
    stopped = 0;
    accepts = true;
  });

  tearDown(() {
    controller.dispose();
    focus.dispose();
  });

  Future<void> show(
    WidgetTester tester, {
    int maxChars = 2000,
    bool working = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatComposer(
              controller: controller,
              focusNode: focus,
              onSend: (text) {
                if (accepts) sent.add(text);
                return accepts;
              },
              onStop: () => stopped++,
              working: working,
              maxChars: maxChars,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('sends what was written, and empties', (tester) async {
    await show(tester);
    await tester.enterText(find.byType(TextField), '서울 공고 찾아줘');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('보내기'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(sent, ['서울 공고 찾아줘']);
    expect(controller.text, isEmpty);
  });

  testWidgets('keeps what was written when it could not go', (tester) async {
    accepts = false;
    await show(tester);
    await tester.enterText(find.byType(TextField), '서울 공고 찾아줘');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('보내기'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(controller.text, '서울 공고 찾아줘');
  });

  testWidgets('blank text does not send', (tester) async {
    await show(tester);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('보내기'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(sent, isEmpty);
  });

  testWidgets('while an answer comes, the button stops it', (tester) async {
    await show(tester, working: true);
    await tester.tap(find.bySemanticsLabel('답 멈추기'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(stopped, 1);
    expect(sent, isEmpty);
  });

  /// Switch Access and Voice Control press what the button says it does.
  testWidgets('assistive technology can press the button', (tester) async {
    final semantics = tester.ensureSemantics();
    final send = find.semantics.byLabel('보내기');
    await show(tester);
    expect(send, isNot(isSemantics(hasTapAction: true)));

    await tester.enterText(find.byType(TextField), '서울 공고 찾아줘');
    await tester.pump();
    tester.semantics.tap(send);
    await tester.pump(const Duration(milliseconds: 300));
    expect(sent, ['서울 공고 찾아줘']);

    await show(tester, working: true);
    tester.semantics.tap(find.semantics.byLabel('답 멈추기'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(stopped, 1);
    semantics.dispose();
  });

  group('at the limit', () {
    testWidgets('typing in the middle leaves the text as it was', (
      tester,
    ) async {
      controller.text = 'abcdefghij';
      await show(tester, maxChars: 10);
      await tester.enterText(find.byType(TextField), 'abcXdefghij');
      await tester.pump();

      expect(controller.text, 'abcdefghij');
      expect(controller.selection.baseOffset, 3);
    });

    testWidgets('a paste is cut short, not what was there', (tester) async {
      controller.text = 'abcde';
      await show(tester, maxChars: 10);
      await tester.enterText(find.byType(TextField), 'ab123456789cde');
      await tester.pump();

      expect(controller.text, 'ab12345cde');
      expect(controller.selection.baseOffset, 7);
    });

    testWidgets('a character is never cut in two', (tester) async {
      await show(tester, maxChars: 3);
      await tester.enterText(find.byType(TextField), 'ab😀');
      await tester.pump();

      expect(controller.text, 'ab');
    });

    testWidgets('the count shows near the limit', (tester) async {
      await show(tester, maxChars: 10);
      await tester.enterText(find.byType(TextField), 'abcdefgh');
      await tester.pump();
      expect(find.text('8 / 10'), findsNothing);

      await tester.enterText(find.byType(TextField), 'abcdefghi');
      await tester.pump();
      expect(find.text('9 / 10'), findsOneWidget);
    });
  });
}
