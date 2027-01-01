import 'dart:math';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/merged_page.dart';
import 'package:flutter_test/flutter_test.dart';

DiaryPage _page([Map<String, dynamic> fields = const {}]) =>
    DiaryPage.fromValue({'role': 'NURSE', 'date': '2026-12-08', ...fields})!;

void main() {
  MergedPage merge(Map<String, dynamic>? theirs, Map<String, dynamic>? mine) =>
      MergedPage.of(
        theirs: theirs == null ? null : _page(theirs),
        mine: mine == null ? null : _page(mine),
      );

  test('a page that one phone took out and the other wrote on stays', () {
    expect(merge(null, {'text': '밤새 바빴다'}).page, _page({'text': '밤새 바빴다'}));
    expect(merge({'text': '밤새 바빴다'}, null).page, _page({'text': '밤새 바빴다'}));
    expect(merge(null, null).page, isNull);
    expect(merge(null, {'text': '밤새 바빴다'}).isJoined, isFalse);
  });

  group('two texts', () {
    for (final (name, theirs, mine, merged, isJoined) in [
      ('the same', '하나\n둘', '하나\n둘', '하나\n둘', false),
      ('one went on', '하나', '하나\n둘', '하나\n둘', false),
      ('the other went on', '하나\n둘\n셋', '하나\n셋', '하나\n둘\n셋', false),
      ('only here', '', '하나', '하나', false),
      ('only there', '하나', ' ', '하나', false),
      ('each something else', '하나\n둘', '하나\n셋', '하나\n둘\n셋', true),
      ('another order', '하나\n둘', '둘\n하나', '하나\n둘', false),
      ('spaces that nobody sees', '하나 \n둘', '하나\n둘\n셋', '하나\n둘\n셋', false),
      ('a line within a line is another one', '하나둘', '하나', '하나둘\n하나', true),
    ]) {
      test(name, () {
        final it = merge({'text': theirs}, {'text': mine});
        expect(it.page!.answerTo(DiaryQuestion.text).trimRight(), merged);
        expect(it.isJoined, isJoined);
      });
    }

    test('each answer goes by itself', () {
      final it = merge(
        {'text': '하나', 'learned': '손 위생'},
        {'text': '하나\n둘', 'next': '인수인계 미리 적기'},
      );
      expect(it.isJoined, isFalse);
      expect(it.page!.answerTo(DiaryQuestion.text), '하나\n둘');
      expect(it.page!.answerTo(DiaryQuestion.learned), '손 위생');
      expect(it.page!.answerTo(DiaryQuestion.next), '인수인계 미리 적기');
    });
  });

  test('where there is room for one, this phone goes first', () {
    final it = merge(
      {'mood': 'sad', 'paper': 'dot', 'place': '72병동', 'later': 1, 'more': 2},
      {'mood': 'good', 'item': 'moon', 'later': 3},
    );
    expect(
      it.page,
      _page({
        'mood': 'good',
        'item': 'moon',
        'paper': 'dot',
        'place': '72병동',
        'later': 3,
        'more': 2,
      }),
    );
  });

  test('the time of the first word stays', () {
    for (final (theirs, mine) in [
      ('2026-12-08T16:10:00', '2026-12-08T22:40:00'),
      ('2026-12-08T22:40:00', '2026-12-08T16:10:00'),
    ]) {
      final it = merge(
        {'text': '하나', 'writtenAt': theirs},
        {'text': '하나', 'writtenAt': mine},
      );
      expect(it.page!.writtenAt, DateTime.utc(2026, 12, 8, 16, 10));
    }
    expect(
      merge(
        {'text': '하나', 'writtenAt': '2026-12-08T16:10:00'},
        {'text': '하나'},
      ).page!.writtenAt,
      DateTime.utc(2026, 12, 8, 16, 10),
    );
  });

  test('of two photos the person chooses one', () {
    final it = merge({'photo': 'theirs'}, {'photo': 'mine'});
    expect(it.page!.photo, 'theirs');
    expect(it.otherPhoto, 'mine');
    for (final (theirs, mine) in [
      ('one', 'one'),
      ('one', null),
      (null, 'one'),
    ]) {
      final it = merge({'photo': ?theirs}, {'photo': ?mine});
      expect(it.page!.photo, 'one');
      expect(it.otherPhoto, isNull);
    }
  });

  test('no line is lost, whatever was written', () {
    final random = Random(3);
    String lines() =>
        [for (var i = random.nextInt(5); i > 0; i--) '${random.nextInt(9)}']
            .join('\n');
    for (var i = 0; i < 2000; i++) {
      final (theirs, mine) = (lines(), lines());
      final it = merge({'text': theirs}, {'text': mine});
      final merged = it.page!.answerTo(DiaryQuestion.text).split('\n');
      expect(merged, containsAll({...theirs.split('\n')}.where(_isWritten)));
      expect(merged, containsAll({...mine.split('\n')}.where(_isWritten)));
      // Merged once more, there is nothing left to tell.
      expect(
        merge({'text': merged.join('\n')}, {'text': mine}).isJoined,
        isFalse,
      );
    }
  });
}

bool _isWritten(String line) => line.isNotEmpty;
