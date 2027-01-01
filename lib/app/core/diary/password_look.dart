import 'dart:math';

import 'package:duty_it/app/core/diary/easy_words.dart';

enum PasswordStrength { weak, good, strong }

/// How well a password locks the diary, by what is guessed first: known words,
/// repeated letters, neighbours on the keyboard and mere digits.
class PasswordLook {
  const PasswordLook._(this.strength, this.words, this.share);

  /// Fewer letters are never enough.
  static const shortest = 10;
  static const longest = 64;

  final PasswordStrength strength;

  /// What there is to say about it.
  final String words;

  /// How much of a text it hides, from none to 1 for all of it.
  final double share;

  bool get isEnough => strength != PasswordStrength.weak;

  /// The letters that every keyboard has. Nobody is to stand before another
  /// phone and find no way to type their password.
  static final _others = RegExp(r'[^\x21-\x7e]');

  static bool hasOtherLetters(String password) => password.contains(_others);

  static const _keyboard = 'qwertyuiopasdfghjklzxcvbnm';
  static const _known = [
    'password', 'passw0rd', 'iloveyou', 'sarang', 'welcome', 'letmein', //
    'hospital', 'dragon', 'nurse', 'duit', 'admin', 'hello', 'happy', 'love',
    'qwer', 'asdf', '1q2w', 'q1w2', 'secret', 'master', 'monkey', 'princess',
    'sunshine', 'korea', 'seoul',
  ];

  /// How many tries it takes, as a power of two.
  static const _fair = 40;
  static const _plenty = 58;

  static PasswordLook of(String password) {
    PasswordLook weak(String words, double share) =>
        PasswordLook._(PasswordStrength.weak, words, min(share, .86));

    if (password.isEmpty) return weak('비밀번호를 치면 한 글자씩 잠겨요', 0);
    if (hasOtherLetters(password)) {
      return weak('영문, 숫자, 기호로 적어요. 어느 자판에서나 똑같이 넣을 수 있게요', .05);
    }

    final length = password.length;
    final typed = password.toLowerCase();
    var counted = 0.0;
    for (var i = 0; i < length; i++) {
      final isPredictable =
          i > 0 &&
          ((typed.codeUnitAt(i) - typed.codeUnitAt(i - 1)).abs() < 2 ||
              _keyboard.contains(typed.substring(i - 1, i + 1)));
      counted += isPredictable ? .25 : 1;
    }
    final isMonotonous = counted < length * .7;
    final known = _known.where(typed.contains);
    for (final word in known) {
      counted -= word.length * .8;
    }

    final kinds = [
      (RegExp('[a-z]'), 26),
      (RegExp('[A-Z]'), 26),
      (RegExp('[0-9]'), 10),
      (RegExp('[^a-zA-Z0-9]'), 20),
    ].where((kind) => password.contains(kind.$1));
    final choices = kinds.fold(0, (sum, kind) => sum + kind.$2);
    var bits = max(counted, .5) * log(choices) / ln2;
    // Letters of one kind only are mostly words.
    if (kinds.length == 1 && choices == 26) bits *= .66;
    final hasOnlyDigits = choices == 10;
    if (hasOnlyDigits) bits *= .4;

    final share = bits / _plenty;
    if (hasOnlyDigits) return weak('숫자만으로는 금방 풀려요. 영문을 섞어 주세요', share);
    if (length < shortest) {
      return weak('아직 읽혀요. ${shortest - length}자만 더 적어요', share);
    }
    if (bits < _fair) {
      return weak(
        known.isNotEmpty
            ? '많이 쓰는 말이 들어 있어서 금방 풀려요'
            : isMonotonous
            ? '되풀이하거나 이어지는 글자가 많아요'
            : '조금만 더 길게 적어요',
        share,
      );
    }
    return bits < _plenty
        ? const PasswordLook._(
            PasswordStrength.good,
            '이 비밀번호로 잠글 수 있어요. 길수록 더 안전해요',
            1,
          )
        : const PasswordLook._(
            PasswordStrength.strong,
            '다 잠겼어요. 듀잇도 읽을 수 없어요',
            1,
          );
  }

  /// Four words that have nothing to do with each other: long enough not to be
  /// guessed, and easy to type on the next phone.
  static String suggest([Random? random]) {
    final source = random ?? Random.secure();
    final words = <String>{};
    while (words.length < 4) {
      words.add(easyWords[source.nextInt(easyWords.length)]);
    }
    return words.join('-');
  }
}
