import 'dart:math' as math;

import 'package:flutter/services.dart';

/// Keeps text within what the server takes, counted in UTF-16 code units as
/// it counts them, never cutting a character in two. What was typed or
/// pasted is cut short, not what was already written, and text still being
/// composed is left alone until it is.
class Utf16LengthLimit extends TextInputFormatter {
  const Utf16LengthLimit(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.length <= max) return newValue;
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue;
    }
    // What came in: the part where the two differ.
    final old = oldValue.text;
    final shorter = math.min(old.length, text.length);
    var head = 0;
    while (head < shorter && old.codeUnitAt(head) == text.codeUnitAt(head)) {
      head++;
    }
    var tail = 0;
    while (tail < shorter - head &&
        old.codeUnitAt(old.length - 1 - tail) ==
            text.codeUnitAt(text.length - 1 - tail)) {
      tail++;
    }
    final room = max - head - tail;
    if (room < 0) {
      // Already longer than the limit, which went down: keep the start.
      final end = _cut(text, max);
      return TextEditingValue(
        text: text.substring(0, end),
        selection: TextSelection.collapsed(
          offset: newValue.selection.baseOffset.clamp(0, end),
        ),
      );
    }
    final keep = _cut(text.substring(head), room);
    return TextEditingValue(
      text: text.substring(0, head + keep) + text.substring(text.length - tail),
      selection: TextSelection.collapsed(offset: head + keep),
    );
  }

  /// How much of [text] fits in [length] units without splitting a pair.
  static int _cut(String text, int length) {
    if (length <= 0) return 0;
    if (length >= text.length) return text.length;
    final unit = text.codeUnitAt(length - 1);
    return unit >= 0xD800 && unit <= 0xDBFF ? length - 1 : length;
  }
}
