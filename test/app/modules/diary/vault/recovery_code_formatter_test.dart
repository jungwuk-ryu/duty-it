import 'package:duty_it/app/modules/diary/widgets/vault/recovery_entry_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A field with [text], and the cursor where the `|` stands in it.
TextEditingValue _at(String text) => TextEditingValue(
  text: text.replaceFirst('|', ''),
  selection: TextSelection.collapsed(offset: text.indexOf('|')),
);

String _shown(TextEditingValue value) =>
    '${value.text.substring(0, value.selection.end)}|'
    '${value.text.substring(value.selection.end)}';

void main() {
  final formatter = RecoveryCodeFormatter();

  /// What becomes of [before] when the keyboard makes [after] of it.
  String edit(String before, String after) =>
      _shown(formatter.formatEditUpdate(_at(before), _at(after)));

  test('groups the letters as they come', () {
    expect(edit('|', 'k|'), 'K|');
    expect(edit('7K3|', '7K3q|'), '7K3Q|');
    expect(edit('7K3Q|', '7K3Q9|'), '7K3Q 9|');
    expect(edit('7K3Q 9XPM 2FTA|', '7K3Q 9XPM 2FTAh|'), '7K3Q 9XPM 2FTA\nH|');
  });

  test('reads what is easily mistaken, and leaves out what is not in it', () {
    expect(edit('|', 'o|'), '0|');
    expect(edit('|', 'il|'), '11|');
    expect(edit('7K|', '7K 가-|'), '7K|');
    expect(
      edit('|', '7k3q-9xpm-2fta-hb4w-6zrc-n8de-zz|'),
      '7K3Q 9XPM 2FTA\nHB4W 6ZRC N8DE|',
    );
  });

  test('takes a letter out across the blank between two groups', () {
    expect(edit('7K3Q 9|', '7K3Q |'), '7K3Q|');
    // The blank is nothing to anybody: the letter before it goes.
    expect(edit('7K3Q |9XPM', '7K3Q|9XPM'), '7K3|9 XPM');
    expect(
      edit('7K3Q 9XPM 2FTA\n|HB', '7K3Q 9XPM 2FTA|HB'),
      '7K3Q 9XPM 2FT|H\nB',
    );
  });

  test('keeps the cursor where somebody corrects a letter', () {
    expect(edit('7K3Q |9XPM', '7K3Q A|9XPM'), '7K3Q A|9XP M');
    expect(edit('7|K3Q 9XPM', '|K3Q 9XPM'), '|K3Q9 XPM');
    expect(edit('7K3Q 9XP|M', '7K3Q 9X|M'), '7K3Q 9X|M');
  });
}
