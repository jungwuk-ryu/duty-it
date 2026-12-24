import 'package:duty_it/app/modules/assistant/widgets/flowing_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// The pieces of text on the screen, each drawn in a style of its own,
  /// without the joiners that keep words whole.
  List<String> pieces(WidgetTester tester) {
    final pieces = <String>[];
    for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
      text.text.visitChildren((span) {
        final piece = span is TextSpan ? span.text : null;
        if (piece != null) pieces.add(piece.replaceAll('\u2060', ''));
        return true;
      });
    }
    return pieces;
  }

  testWidgets('an emoji flows in whole, never cut in two', (tester) async {
    // Two code units each, or, as the nurse and the flag, several emoji put
    // together into one.
    const text = '안녕하세요 😊 오늘도 👩‍⚕️ 힘내세요 🎉🎉 한국 🇰🇷 화이팅 💪🏽';
    final whole = text.characters.toSet();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FlowingText(text: text, memo: RevealMemo()),
        ),
      ),
    );
    final broken = <String>{};
    var steps = 0;
    for (var frame = 0; frame < 120; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      // Half an emoji is not text, and drawing it is reported as an error.
      expect(tester.takeException(), isNull, reason: 'frame $frame');
      final shown = pieces(tester);
      if (shown.length > 1) steps++;
      for (final piece in shown) {
        broken.addAll(piece.characters.where((c) => !whole.contains(c)));
      }
    }

    expect(steps, greaterThan(20), reason: 'the newest characters fade in');
    expect(broken, isEmpty);
    expect(pieces(tester).join(), text);
  });
}
