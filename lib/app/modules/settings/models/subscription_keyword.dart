/// The server's rule for keyword alerts (KeywordMatcher), so the app reads a
/// keyword as the server does: case, spacing and punctuation do not count,
/// and each word of a keyword must appear within one of the fields.
abstract final class SubscriptionKeyword {
  static const maxLength = 50;

  static final _whitespace = RegExp(r'\s+');
  static final _notLetterOrDigit = RegExp(r'[^\p{L}\p{N}]', unicode: true);

  /// The keyword as it is stored: trimmed, with single spaces.
  static String clean(String keyword) =>
      keyword.trim().replaceAll(_whitespace, ' ');

  /// The form words are compared in: lower case, letters and digits only.
  /// Full-width letters and digits, which Korean keyboards can type, read as
  /// their usual forms: the part of the server's NFKC folding people meet.
  static String normalize(String text) => String.fromCharCodes([
    for (final rune in text.runes)
      rune >= 0xFF01 && rune <= 0xFF5E ? rune - 0xFEE0 : rune,
  ]).toLowerCase().replaceAll(_notLetterOrDigit, '');

  /// The keyword's words, without the ones that have no letter or digit.
  static List<String> words(String keyword) => [
    ...{
      for (final word in keyword.split(_whitespace))
        if (normalize(word) case final normalized when normalized.isNotEmpty)
          normalized,
    },
  ];

  /// Two keywords with the same words are the same alarm condition.
  static String identity(String keyword) => (words(keyword)..sort()).join(' ');

  /// Whether every word of [keyword] is in one of [fields].
  static bool matches(String keyword, Iterable<String?> fields) {
    final keywordWords = words(keyword);
    if (keywordWords.isEmpty) return false;
    final normalized = [
      for (final field in fields)
        if (field != null) normalize(field),
    ];
    return keywordWords.every(
      (word) => normalized.any((field) => field.contains(word)),
    );
  }
}
