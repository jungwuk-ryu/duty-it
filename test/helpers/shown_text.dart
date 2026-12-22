import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Like [find.text], for text as it reads: the joiners that keep Korean
/// words whole on a line (AppUtils.keepWords) are left out before matching.
Finder findText(String text, {bool findRichText = false}) =>
    _find((shown) => shown == text, 'text "$text"', findRichText: findRichText);

/// Like [find.textContaining], for text as it reads.
Finder findTextContaining(String text, {bool findRichText = false}) => _find(
  (shown) => shown.contains(text),
  'text containing "$text"',
  findRichText: findRichText,
);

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
  return text != null && matches(text.replaceAll('\u2060', ''));
}, description: description);
