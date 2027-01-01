/// Finding Korean names by a part of them, or by the first consonants of their
/// syllables alone: `ㅈㅅ` finds 지수.
abstract final class HangulSearch {
  static const _initials = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ';

  /// A tense consonant is filed under its plain one, as in a phone book.
  static const _plain = {'ㄲ': 'ㄱ', 'ㄸ': 'ㄷ', 'ㅃ': 'ㅂ', 'ㅆ': 'ㅅ', 'ㅉ': 'ㅈ'};

  static final _spaces = RegExp(r'\s+');
  static final _onlyInitials = RegExp('^[ㄱ-ㅎ]+\$');

  static String _initialOf(int unit) => unit < 0xAC00 || unit > 0xD7A3
      ? String.fromCharCode(unit)
      : _initials[(unit - 0xAC00) ~/ 588];

  /// Whether [text] holds what was typed in [query]. An empty one finds all.
  static bool finds(String query, String text) {
    final wanted = query.replaceAll(_spaces, '').toLowerCase();
    if (wanted.isEmpty) return true;
    final name = text.replaceAll(_spaces, '').toLowerCase();
    if (name.contains(wanted)) return true;
    if (!_onlyInitials.hasMatch(wanted)) return false;
    return name.codeUnits.map(_initialOf).join().contains(wanted);
  }

  /// What [text] is filed under: `ㄱ`, `A`, or `#`.
  static String headingOf(String text) {
    final trimmed = text.trimLeft();
    if (trimmed.isEmpty) return '#';
    final first = _initialOf(trimmed.codeUnitAt(0));
    if (_initials.contains(first)) return _plain[first] ?? first;
    final upper = first.toUpperCase();
    final unit = upper.codeUnitAt(0);
    return unit >= 0x41 && unit <= 0x5A ? upper : '#';
  }
}
