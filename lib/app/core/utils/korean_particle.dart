/// Korean endings that change with the sound of the word before them.
abstract final class KoreanParticle {
  /// 을 after a final consonant, 를 after a vowel.
  static String object(String noun) => _endsInVowel(noun) ? '를' : '을';

  /// 이 after a final consonant, 가 after a vowel.
  static String subject(String noun) => _endsInVowel(noun) ? '가' : '이';

  /// 은 after a final consonant, 는 after a vowel.
  static String topic(String noun) => _endsInVowel(noun) ? '는' : '은';

  /// 과 after a final consonant, 와 after a vowel.
  static String and(String noun) => _endsInVowel(noun) ? '와' : '과';

  /// 이에요 after a final consonant, 예요 after a vowel.
  static String isA(String noun) => _endsInVowel(noun) ? '예요' : '이에요';

  /// 이었어요 after a final consonant, 였어요 after a vowel.
  static String wasA(String noun) => _endsInVowel(noun) ? '였어요' : '이었어요';

  /// 이라 after a final consonant, 라 after a vowel.
  static String being(String noun) => _endsInVowel(noun) ? '라' : '이라';

  /// 으로 after a final consonant, 로 after a vowel or ㄹ.
  static String by(String noun) =>
      _endsInVowel(noun) || _finalOf(noun) == 8 ? '로' : '으로';

  static bool _endsInVowel(String noun) => _finalOf(noun) == 0;

  /// Which final consonant [noun] ends in, 0 for none. Null when its last
  /// character is not Korean.
  static int? _finalOf(String noun) {
    if (noun.isEmpty) return null;
    final last = noun.codeUnitAt(noun.length - 1);
    return last < 0xAC00 || last > 0xD7A3 ? null : (last - 0xAC00) % 28;
  }
}
