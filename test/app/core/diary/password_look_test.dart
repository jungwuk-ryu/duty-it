import 'dart:math';

import 'package:duty_it/app/core/diary/easy_words.dart';
import 'package:duty_it/app/core/diary/password_look.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a password that is guessed soon does not do', () {
    for (final (password, words) in [
      ('', '비밀번호를 치면 한 글자씩 잠겨요'),
      ('nabi7', '아직 읽혀요. 5자만 더 적어요'),
      ('Tk9#wq2Lm', '아직 읽혀요. 1자만 더 적어요'),
      ('19950312010', '숫자만으로는 금방 풀려요. 영문을 섞어 주세요'),
      ('nurse12345', '많이 쓰는 말이 들어 있어서 금방 풀려요'),
      ('Password2026', '많이 쓰는 말이 들어 있어서 금방 풀려요'),
      ('aaaaaaaaaaaa', '되풀이하거나 이어지는 글자가 많아요'),
      ('abcdefghijkl', '되풀이하거나 이어지는 글자가 많아요'),
      ('zxcvbnmlkjhg', '되풀이하거나 이어지는 글자가 많아요'),
      ('sunrisemoon', '조금만 더 길게 적어요'),
    ]) {
      test('“$password”', () {
        final look = PasswordLook.of(password);
        expect(look.words, words);
        expect(look.isEnough, isFalse);
        expect(look.share, inInclusiveRange(0, .86));
      });
    }

    test('letters that another keyboard does not have', () {
      for (final password in ['봄날의간호사7', 'spring day 77', 'café-au-lait-9']) {
        final look = PasswordLook.of(password);
        expect(look.isEnough, isFalse, reason: password);
        expect(look.words, startsWith('영문, 숫자, 기호로 적어요.'));
        expect(PasswordLook.hasOtherLetters(password), isTrue);
      }
      expect(PasswordLook.hasOtherLetters('Tk9#wq2Lm'), isFalse);
    });
  });

  test('a long enough one locks all of a text', () {
    final good = PasswordLook.of('plum7river');
    expect(good.strength, PasswordStrength.good);
    expect(good.words, '이 비밀번호로 잠글 수 있어요. 길수록 더 안전해요');
    final strong = PasswordLook.of('snow-latte-otter-piano');
    expect(strong.strength, PasswordStrength.strong);
    expect(strong.words, '다 잠겼어요. 듀잇도 읽을 수 없어요');
    for (final look in [good, strong]) {
      expect(look.isEnough, isTrue);
      expect(look.share, 1);
    }
  });

  test('more letters never show more of the text again', () {
    const password = 'plumriverotter';
    var before = -1.0;
    for (var length = 0; length <= password.length; length++) {
      final share = PasswordLook.of(password.substring(0, length)).share;
      expect(share, greaterThanOrEqualTo(before), reason: '$length letters');
      before = share;
    }
  });

  test('the words are short, plain and each there once', () {
    expect(easyWords, hasLength(2048));
    expect(easyWords.toSet(), hasLength(2048));
    expect(easyWords, everyElement(matches(r'^[a-z]{3,6}$')));
  });

  test('what is suggested always does, and is never the same', () {
    final source = Random(7);
    final suggested = {
      for (var i = 0; i < 2000; i++) PasswordLook.suggest(source),
    };
    expect(suggested, hasLength(2000));
    for (final password in suggested) {
      expect(password.split('-').toSet(), hasLength(4));
      expect(password.length, lessThanOrEqualTo(PasswordLook.longest));
      expect(
        PasswordLook.of(password).strength,
        PasswordStrength.strong,
        reason: password,
      );
    }
  });
}
