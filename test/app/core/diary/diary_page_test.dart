import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime.utc(2026, 12, 17);
  final now = DateTime.utc(2026, 12, 18, 0, 26, 41, 7);
  final blank = DiaryPage.blank(DiaryRole.nurse, day);

  test('is for nurses and students', () {
    expect(DiaryRole.of(DutyRole.nurse), DiaryRole.nurse);
    expect(DiaryRole.of(DutyRole.student), DiaryRole.student);
    expect(DiaryRole.of(DutyRole.waiting), isNull);
    expect(DiaryRole.of(null), isNull);
  });

  test('has nothing on it at first', () {
    expect(blank.isEmpty, isTrue);
    expect(blank.gist, '');
    expect(blank.paper, PlainPaper.blank);
    expect(blank.item, isNull);
    expect(blank.writtenAt, isNull);
    expect(blank.value, {'role': 'NURSE', 'date': '2026-12-17'});
  });

  test('keeps the time of the first word whatever comes later', () {
    final first = blank.edited({'text': '첫 야간'}, now: now);
    expect(first.writtenAt, DateTime.utc(2026, 12, 18, 0, 26, 41));
    expect(first.isEmpty, isFalse);

    final later = first.edited({
      'text': '첫 야간, 잘 버텼다',
      'mood': 'proud',
    }, now: now.add(const Duration(days: 3)));
    expect(later.writtenAt, first.writtenAt);
    expect(later.mood, DiaryMood.proud);
  });

  test('is no writing to choose what it looks like', () {
    final dressed = blank.edited({'item': 'star', 'paper': 'dot'}, now: now);
    expect(dressed.writtenAt, isNull);
    expect(dressed.isEmpty, isFalse);
    expect(dressed.paper, PlainPaper.dot);
    expect(dressed.item, 'star');
    expect(
      dressed.edited({'mood': 'ok'}, now: now).writtenAt,
      DateTime.utc(2026, 12, 18, 0, 26, 41),
    );
  });

  test('is empty again once everything was taken off', () {
    final written = blank.edited({'text': '메모', 'mood': 'sad'}, now: now);
    final erased = written.edited({'text': '', 'mood': null}, now: now);
    expect(erased.isEmpty, isTrue);
    // Spaces are nothing either, though they are still being typed.
    expect(blank.edited({'text': '  \n'}, now: now).isEmpty, isTrue);
  });

  test('stands for itself with the first answer there is', () {
    final page = blank.edited({'next': ' 수혈 순서 다시 보기 '}, now: now);
    expect(page.gist, '수혈 순서 다시 보기');
    expect(page.edited({'learned': '검체 순서'}, now: now).gist, '검체 순서');
  });

  test('leaves alone what a later version of the app put on it', () {
    final value = {
      'role': 'STUDENT',
      'date': '2026-11-25',
      'text': '활력징후 재기',
      'mood': 'excited',
      'paper': 'night',
      'weather': {'sky': 'snow'},
    };
    final page = DiaryPage.fromValue(value)!;
    expect(page.role, DiaryRole.student);
    expect(page.day, DateTime.utc(2026, 11, 25));
    // Neither is one this version has.
    expect(page.mood, isNull);
    expect(page.paper, PlainPaper.blank);

    final edited = page.edited({'text': ''}, now: now);
    expect(edited.isEmpty, isFalse);
    expect(edited.value['weather'], {'sky': 'snow'});
    expect(edited.value['mood'], 'excited');
  });

  test('is not read from what is no page', () {
    for (final value in <Object?>[
      null,
      'text',
      const <String, dynamic>{},
      {'role': 'NURSE'},
      {'role': 'DOCTOR', 'date': '2026-12-17'},
      {'role': 'NURSE', 'date': '2026-13-40'},
      {'role': 'NURSE', 'date': '2026-2-3'},
      {'role': 'NURSE', 'date': 20261217},
    ]) {
      expect(DiaryPage.fromValue(value), isNull, reason: '$value');
    }
  });

  test('says which fields hold what no text is as empty', () {
    final page = DiaryPage.fromValue({
      'role': 'NURSE',
      'date': '2026-12-17',
      'text': 7,
      'item': 3,
      'writtenAt': 'yesterday',
    })!;
    expect(page.answerTo(DiaryQuestion.text), '');
    expect(page.item, isNull);
    expect(page.writtenAt, isNull);
  });
}
