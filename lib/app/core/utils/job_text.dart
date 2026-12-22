/// Text employers type into a posting's free fields.
abstract final class JobText {
  /// The items of a list such as `간호사 면허증, 자격증 사본(해당자, 1부)`,
  /// split only where brackets do not hold them together.
  static List<String> items(String text, {String separators = ',;\n'}) {
    final items = <String>[];
    final item = StringBuffer();
    var depth = 0;
    void end() {
      final cleaned = clean(item.toString());
      // "요양보호사 자격증⏎(채용 시 제출)" is one item on two lines.
      if (items.isNotEmpty && RegExp(r'^\([^)]*\)$').hasMatch(cleaned)) {
        items.last = '${items.last}$cleaned';
      } else if (cleaned.isNotEmpty) {
        items.add(cleaned);
      }
      item.clear();
    }

    final joined = text
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'출\s*,\s*퇴근'), '출퇴근');
    for (final char in joined.split('')) {
      if (char == '(' || char == '[') depth++;
      if (char == ')' || char == ']') depth = depth == 0 ? 0 : depth - 1;
      // A bracket nobody closed ends with its line.
      if (char == '\n') depth = 0;
      if (depth == 0 && separators.contains(char)) {
        end();
      } else {
        item.write(char);
      }
    }
    end();
    return items;
  }

  /// Splits Work24's `이력서,기타(자격증 사본)` into the boxes that were ticked
  /// and what was typed for anything else.
  static (String ticked, String typed) other(String text) {
    final match = RegExp(
      r'^(.*?)[,\s]*\(?기타\s*[:(](.*?)\)?\s*$',
      dotAll: true,
    ).firstMatch(text);
    return match == null ? (text, '') : (match[1]!, match[2]!);
  }

  /// [text] on one line and without its bullet, or empty when it says nothing.
  static String clean(String text) {
    final line = text
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceFirst(_bullet, '')
        .replaceFirst(RegExp(r'[\s,.;*★]+$'), '')
        .trim();
    return _nothing.hasMatch(line) ? '' : line;
  }

  /// [text] with its lines but no blank ones, or null when it says nothing.
  static String? block(String text) {
    final lines = [
      for (final line in text.replaceAll('\r', '\n').split('\n'))
        if (line.trim().isNotEmpty) line.replaceAll(RegExp(r'\s+'), ' ').trim(),
    ];
    final joined = lines.join('\n');
    return clean(joined).isEmpty ? null : joined;
  }

  /// Whether [text] is long numbered prose, as public institutions write, and
  /// no list.
  static bool isProse(String text) {
    final lines = [
      for (final line in text.replaceAll('\r', '\n').split('\n'))
        if (line.trim().isNotEmpty) line,
    ];
    return lines.length > 1 && text.length > 160 || lines.length > 8;
  }

  static final _bullet = RegExp(
    r'^(?:[-–•·∙ㆍ‧・*○◦●□ㅁ■▪※★☆◆◇▶▷>ㅇ❍]+\s*|[Oo]\s+|\(?\d{1,2}[.)](?!\d)\s*)+',
  );
  static final _nothing = RegExp(
    r'^(?:[\s.,()/~*–-]*|등|없음|무관|해당\s*(?:사항\s*)?없음|그\s*외\s*없음)$',
  );
}
