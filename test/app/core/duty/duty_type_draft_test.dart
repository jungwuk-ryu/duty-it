import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_type_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final roster = DutyRoster.empty;

  test('brings along the hours usual for a kind', () {
    final draft = DutyTypeDraft()..kind = DutyKind.night;
    expect((draft.start, draft.end), (23 * 60, 7 * 60));
    expect(draft.length, 8 * 60);
    draft.kind = DutyKind.day;
    expect((draft.start, draft.end), (7 * 60, 15 * 60));
  });

  test('leaves hours that were written down alone', () {
    final draft = DutyTypeDraft()
      ..kind = DutyKind.day
      ..start = 6 * 60 + 30
      ..kind = DutyKind.education;
    expect((draft.start, draft.end), (6 * 60 + 30, 15 * 60));
    // A day off has no hours, but they are there again after it.
    draft.kind = DutyKind.off;
    expect(draft.hasHours, isFalse);
    draft.kind = DutyKind.day;
    expect((draft.start, draft.end), (6 * 60 + 30, 15 * 60));
  });

  test('starts from how it is written elsewhere', () {
    ({String letter, String name}) written(String word) {
      final draft = DutyTypeDraft.written(word);
      expect(draft.kind, isNull);
      return (letter: draft.letter, name: draft.name);
    }

    expect(written('M'), (letter: 'M', name: ''));
    expect(written('미드'), (letter: '미드', name: '미드'));
    expect(written('중간근무'), (letter: '', name: '중간근무'));
    expect(written('아주 길게 적어 둔 근무 이름'), (letter: '', name: ''));
  });

  test('names what is missing, from the top down', () {
    final draft = DutyTypeDraft();
    DutyTypeField? field() => draft.problemIn(roster)?.$1;
    expect(field(), DutyTypeField.letter);
    draft.letter = ' M ';
    expect(field(), DutyTypeField.name);
    draft.name = '미드';
    expect(field(), DutyTypeField.kind);
    draft.kind = DutyKind.day;
    expect(field(), isNull);
    draft.end = null;
    expect(field(), DutyTypeField.times);
    expect(draft.length, isNull);
    draft.end = draft.start;
    expect(field(), DutyTypeField.times);
    expect(draft.length, isNull);
  });

  test('takes no letter that is in use', () {
    final draft = DutyTypeDraft()
      ..letter = 'D'
      ..name = '데이 2'
      ..kind = DutyKind.day;
    expect(draft.problemIn(roster), (
      DutyTypeField.letter,
      "'데이'에서 이미 쓰는 글자예요",
    ));
    // Its own is not in its way.
    final own = DutyTypeDraft.of(DutyType.builtInById['D']!)..start = 6 * 60;
    expect(own.problemIn(roster), isNull);
  });

  test('every idea can be saved as it is', () {
    for (final idea in DutyTypeDraft.ideas) {
      final draft = DutyTypeDraft()..fill(idea);
      expect(draft.problemIn(roster), isNull, reason: idea.name);
      final type = draft.toType('x');
      expect(type.name, idea.name);
      expect(type.leaveQuarters, idea.leaveQuarters);
      expect(type.hasTimes, idea.start != null);
    }
  });

  test('keeps only what its kind can have', () {
    final draft = DutyTypeDraft()
      ..letter = ' 콜 '
      ..name = ' 콜 대기 '
      ..kind = DutyKind.call
      ..countsWholeStandby = true
      ..leaveQuarters = 2;
    final standby = draft.toType('c1');
    expect(standby.letter, '콜');
    expect(standby.name, '콜 대기');
    expect(standby.countsWholeStandby, isTrue);
    expect(standby.leaveQuarters, 0);

    final leave = (draft..kind = DutyKind.leave).toType('c1');
    expect(leave.leaveQuarters, 2);
    expect(leave.hasTimes, isFalse);
    expect(leave.countsWholeStandby, isFalse);
  });

  test('a letter nobody knows asks for all the rest', () {
    final draft = DutyTypeDraft.of(
      const DutyType(
        id: 'p1',
        letter: 'P',
        name: 'P',
        kind: DutyKind.unknown,
        sortOrder: 3,
      ),
    );
    expect(draft.name, isEmpty);
    expect(draft.kind, isNull);
    expect(draft.problemIn(roster)!.$1, DutyTypeField.name);
    draft
      ..name = '프리셉터'
      ..kind = DutyKind.day;
    expect(draft.toType('p1').sortOrder, 3);
  });
}
