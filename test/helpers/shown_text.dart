import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Like [find.text], for text as it reads: what keeps Korean words and short
/// phrases whole on a line (AppUtils.keepWords, keepWhole) is left out before
/// matching.
Finder findText(String text, {bool findRichText = false}) =>
    _find((shown) => shown == text, 'text "$text"', findRichText: findRichText);

/// Like [find.textContaining], for text as it reads.
Finder findTextContaining(String text, {bool findRichText = false}) => _find(
  (shown) => shown.contains(text),
  'text containing "$text"',
  findRichText: findRichText,
);

/// The font that the text found by [text] is drawn in.
String? fontOf(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .text
    .style
    ?.fontFamily;

Finder _find(
  bool Function(String shown) matches,
  String description, {
  required bool findRichText,
}) => find.byWidgetPredicate((widget) {
  final text = switch (widget) {
    EditableText(:final controller) => controller.text,
    RichText(:final text) when findRichText => text.toPlainText(),
    Text(:final data?) when !findRichText => data,
    Text(:final textSpan?) when !findRichText => textSpan.toPlainText(),
    _ => null,
  };
  return text != null &&
      matches(text.replaceAll('\u2060', '').replaceAll('\u00A0', ' '));
}, description: description);
