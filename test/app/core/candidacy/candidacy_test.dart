import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

const _document = SelectionStep.documentResult;
const _interview = SelectionStep.interview;
const _final = SelectionStep.finalResult;

SelectionDays _on(String first, [String? last]) =>
    SelectionDays(dutyDate(first), last == null ? null : dutyDate(last));

/// What the posting tells of, all three of them.
final _posted = SelectionSchedule({
  _document: _on('2027-01-08'),
  _interview: _on('2027-01-14', '2027-01-15'),
  _final: _on('2027-01-22'),
});

Candidacy _at(
  int id, {
  String? applied = '2026-12-11',
  SelectionSchedule? schedule,
  Set<SelectionStep> own = const {},
}) => Candidacy(
  postingId: id,
  appliedOn: applied == null ? null : dutyDate(applied),
  schedule: schedule ?? _posted,
  own: own,
);

void main() {
  group('what is written', () {
    test('is just what the server takes', () {
      expect(_at(1, own: {_final}).toValue(), {
        'appliedOn': '2026-12-11',
        'documentResultOn': '2027-01-08',
        'documentResultManual': false,
        'interviewOn': '2027-01-14',
        'interviewUntil': '2027-01-15',
        'interviewManual': false,
        'finalResultOn': '2027-01-22',
        'finalResultManual': true,
        'alarm': true,
      });
    });

    test('says null for what is not known, and for the end of one day', () {
      final value = const Candidacy(postingId: 1)
          .on(_interview, _on('2027-01-14'), isOwn: true)
          .toValue();
      expect(value['appliedOn'], isNull);
      expect(value['documentResultOn'], isNull);
      expect(value['interviewOn'], '2027-01-14');
      expect(value.containsKey('interviewUntil'), isTrue);
      expect(value['interviewUntil'], isNull);
    });

    test('comes back the same', () {
      for (final candidacy in [
        const Candidacy(postingId: 3),
        _at(3),
        _at(3, applied: null, own: {_document, _interview}),
        _at(3).copyWith(alarm: false).on(_document, null, isOwn: true),
      ]) {
        expect(Candidacy.fromValue(3, candidacy.toValue()), candidacy);
      }
    });

    test('has the names the records have, those of a step together', () {
      final names = _at(1).toValue().keys;
      expect(names, unorderedEquals(DutyCollection.applications.fields));
      expect(DutyCollection.applications.setTogether, [
        for (final step in SelectionStep.values)
          names.where((name) => name.startsWith(step.name)),
      ]);
    });

    test('is read as far as it makes sense', () {
      final candidacy = Candidacy.fromValue(1, const {
        'appliedOn': 'tomorrow',
        'interviewOn': '2027-01-14',
        'interviewUntil': '2027-01-10',
        'finalResultOn': 20270122,
      });
      expect(candidacy.hasApplied, isFalse);
      expect(candidacy.schedule[_interview], _on('2027-01-14'));
      expect(candidacy.schedule[_final], isNull);
      expect(candidacy.alarm, isTrue);
    });
  });

  test('says where each day comes from', () {
    final candidacy = _at(1)
        .on(_document, null, isOwn: true)
        .on(_interview, _on('2027-01-14'), isOwn: true);
    expect(candidacy.sourceOf(_document), DaysSource.cleared);
    expect(candidacy.sourceOf(_interview), DaysSource.own);
    expect(candidacy.sourceOf(_final), DaysSource.posting);
    expect(const Candidacy(postingId: 1).sourceOf(_final), DaysSource.open);
    expect(
      candidacy.on(_interview, _posted[_interview], isOwn: false),
      _at(1).on(_document, null, isOwn: true),
      reason: 'back to what the posting says',
    );
  });

  group('a step is over', () {
    List<SelectionStep> over(Candidacy candidacy, String today) => [
      for (final step in SelectionStep.values)
        if (candidacy.isOver(step, dutyDate(today))) step,
    ];

    test('once its last day has gone', () {
      final candidacy = _at(1);
      expect(over(candidacy, '2027-01-08'), isEmpty);
      expect(over(candidacy, '2027-01-09'), [_document]);
      expect(over(candidacy, '2027-01-15'), [_document]);
      expect(over(candidacy, '2027-01-16'), [_document, _interview]);
      expect(over(candidacy, '2027-01-23'), SelectionStep.values);
    });

    test('without a day once a later one has come', () {
      final unread = _at(
        1,
        schedule: SelectionSchedule({_interview: _on('2027-01-14')}),
      );
      expect(over(unread, '2027-01-13'), isEmpty);
      expect(over(unread, '2027-01-14'), [_document]);
      expect(over(unread, '2027-01-15'), [_document, _interview]);
      expect(over(const Candidacy(postingId: 1), '2027-01-15'), isEmpty);
    });
  });

  group('a posting that changes', () {
    final before = _posted.on(_final, null);
    final moved = before
        .on(_interview, _on('2027-01-18'))
        .on(_final, _on('2027-01-25'));

    test('takes along the days that came from it', () {
      final candidacy = _at(1, schedule: before);
      final after = candidacy.following(moved, before: before);
      expect(after.schedule, moved);
      expect(after.own, isEmpty);
    });

    test('leaves the days somebody set', () {
      final candidacy = _at(
        1,
        schedule: before,
      ).on(_interview, _on('2027-01-15'), isOwn: true);
      final after = candidacy.following(moved, before: before);
      expect(after.schedule[_interview], _on('2027-01-15'));
      expect(after.sourceOf(_interview), DaysSource.own);
      expect(after.schedule[_final], _on('2027-01-25'));
    });

    test('fills a day somebody cleared only with another one', () {
      final candidacy = _at(
        1,
        schedule: before,
      ).on(_interview, null, isOwn: true);
      expect(candidacy.following(before, before: before), candidacy);
      final after = candidacy.following(moved, before: before);
      expect(after.schedule[_interview], _on('2027-01-18'));
      expect(after.sourceOf(_interview), DaysSource.posting);
    });

    test('takes nothing away by no longer telling of a day', () {
      final candidacy = _at(1);
      expect(
        candidacy.following(SelectionSchedule.none, before: _posted),
        candidacy,
      );
    });
  });

  group('interviews on the same day', () {
    final today = dutyDate('2027-01-10');
    Candidacy interviewOn(int id, String first, [String? last]) =>
        _at(id, schedule: SelectionSchedule({_interview: _on(first, last)}));

    test('are found, with the place that has another day', () {
      final [clash] = InterviewClash.among([
        interviewOn(1, '2027-01-14'),
        interviewOn(2, '2027-01-14', '2027-01-15'),
        interviewOn(3, '2027-01-19'),
        const Candidacy(postingId: 4),
      ], today: today);
      expect(clash.days, _on('2027-01-14'));
      expect(clash.postings, [1, 2]);
      expect(clash.wayOut, (posting: 2, day: dutyDate('2027-01-15')));
    });

    test('have no way out where the other day is taken as well', () {
      final clashes = InterviewClash.among([
        interviewOn(1, '2027-01-14'),
        interviewOn(2, '2027-01-14', '2027-01-15'),
        interviewOn(3, '2027-01-15'),
      ], today: today);
      expect(clashes.map((clash) => clash.postings), [
        [1, 2],
        [2, 3],
      ]);
      expect(clashes.map((clash) => clash.wayOut), [null, null]);
    });

    test('are one clash over all the days they share', () {
      final [clash] = InterviewClash.among([
        interviewOn(1, '2027-01-13', '2027-01-15'),
        interviewOn(2, '2027-01-14', '2027-01-16'),
      ], today: today);
      expect(clash.days, _on('2027-01-14', '2027-01-15'));
      expect(clash.wayOut, (posting: 1, day: dutyDate('2027-01-13')));
    });

    test('are no matter once the day has gone', () {
      List<InterviewClash> on(String day) => InterviewClash.among([
        interviewOn(1, '2027-01-14'),
        interviewOn(2, '2027-01-14', '2027-01-15'),
      ], today: dutyDate(day));
      expect(on('2027-01-14'), hasLength(1));
      expect(on('2027-01-15'), isEmpty);
    });
  });
}
