import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/candidacy_standing.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

SelectionDays _on(String first, [String? last]) =>
    SelectionDays(dutyDate(first), last == null ? null : dutyDate(last));

final _posted = SelectionSchedule({
  SelectionStep.documentResult: _on('2027-01-08'),
  SelectionStep.interview: _on('2027-01-14', '2027-01-15'),
  SelectionStep.finalResult: _on('2027-01-22'),
});

CandidacyStanding _at(
  String today, {
  int id = 1,
  bool hasApplied = true,
  SelectionSchedule? schedule,
  String? deadline = '2027-01-05',
}) => CandidacyStanding(
  Candidacy(
    postingId: id,
    appliedOn: hasApplied ? dutyDate('2026-12-11') : null,
    schedule: schedule ?? _posted,
  ),
  today: dutyDate(today),
  deadline: deadline == null ? null : dutyDate(deadline),
);

void main() {
  test('says what comes next and when', () {
    expect(
      {
        for (final day in [
          '2026-12-29',
          '2027-01-07',
          '2027-01-08',
          '2027-01-09',
          '2027-01-13',
          '2027-01-14',
          '2027-01-15',
          '2027-01-16',
          '2027-01-22',
          '2027-01-23',
        ])
          day: _at(day).words,
      },
      {
        '2026-12-29': '서류 발표 10일 뒤',
        '2027-01-07': '내일 서류 발표',
        '2027-01-08': '오늘 서류 발표',
        '2027-01-09': '면접 5일 뒤',
        '2027-01-13': '내일 면접',
        '2027-01-14': '면접 기간이에요',
        '2027-01-15': '면접 기간이에요',
        '2027-01-16': '최종 발표 6일 뒤',
        '2027-01-22': '오늘 최종 발표',
        '2027-01-23': '모두 지났어요',
      },
    );
  });

  test('says what is waited for without a day', () {
    expect(
      _at('2026-12-29', schedule: SelectionSchedule.none).words,
      '서류 발표를 기다려요',
    );
    final unread = SelectionSchedule({
      SelectionStep.documentResult: _on('2027-01-08'),
    });
    expect(_at('2027-01-09', schedule: unread).words, '면접을 기다려요');
  });

  test('goes by the day that is known where the one before it is not', () {
    final unread = SelectionSchedule({
      SelectionStep.interview: _on('2027-01-14'),
    });
    final standing = _at('2027-01-12', schedule: unread);
    expect(standing.words, '면접 2일 뒤');
    expect(standing.stops.map((stop) => stop.isNext), [
      false,
      false,
      true,
      false,
    ]);
    expect(_at('2027-01-15', schedule: unread).words, '최종 발표를 기다려요');
  });

  test('says how long there is to apply before that', () {
    String words(String day, {String? deadline = '2027-01-05'}) =>
        _at(day, hasApplied: false, deadline: deadline).words;
    expect(words('2026-12-29'), '마감 7일 뒤');
    expect(words('2027-01-04'), '내일 마감');
    expect(words('2027-01-05'), '오늘 마감');
    expect(words('2027-01-06'), '마감이 지났어요');
    expect(words('2026-12-29', deadline: null), '준비 중');
  });

  test('moves a little closer to what comes next with every day', () {
    double progress(String day, {bool hasApplied = true}) =>
        _at(day, hasApplied: hasApplied).progress;
    expect(progress('2026-12-29', hasApplied: false), 0);
    // 28 days from applying to the results of the papers.
    expect(progress('2026-12-25'), closeTo(.5, .001));
    expect(progress('2027-01-01'), closeTo(.75, .001));
    // Never on a stop before its day, nor still on the one behind.
    expect(progress('2026-12-11'), closeTo(.12, .001));
    expect(progress('2027-01-07'), closeTo(.88, .001));
    expect(progress('2027-01-08'), 1);
    expect(progress('2027-01-11'), closeTo(1.5, .001));
    expect(progress('2027-01-15'), 2);
    expect(progress('2027-01-23'), 3);
    // Halfway where nobody knows how long it takes.
    expect(_at('2026-12-29', schedule: SelectionSchedule.none).progress, .5);
    final gap = SelectionSchedule({SelectionStep.interview: _on('2027-01-14')});
    expect(_at('2027-01-20', schedule: gap).progress, 2.5);
  });

  test('says how long until then beside its name', () {
    String? countdown(String day, {bool hasApplied = true}) =>
        _at(day, hasApplied: hasApplied).countdown;
    expect(countdown('2026-12-29'), '10일 뒤');
    expect(countdown('2027-01-07'), '내일');
    expect(countdown('2027-01-08'), '오늘');
    expect(countdown('2027-01-15'), '기간 중');
    expect(countdown('2027-01-23'), isNull);
    expect(countdown('2026-12-29', hasApplied: false), '7일 뒤');
    expect(countdown('2027-01-06', hasApplied: false), isNull);
  });

  test('shows the whole way with what is behind and what is next', () {
    final stops = _at('2027-01-10').stops;
    expect(stops.map((stop) => stop.label), ['지원', '서류 발표', '면접', '최종 발표']);
    expect(stops.map((stop) => stop.isOver), [true, true, false, false]);
    expect(stops.map((stop) => stop.isNext), [false, false, true, false]);
    expect(stops.first.days, _on('2026-12-11'));

    final before = _at('2027-01-10', hasApplied: false).stops;
    expect(before.first, (
      label: '마감',
      days: _on('2027-01-05'),
      isOver: false,
      isNext: true,
    ));
    expect(before.any((stop) => stop.isOver), isFalse);
  });

  test('puts first what happens first', () {
    final standings = [
      _at('2027-01-23', id: 1),
      _at('2027-01-23', id: 2, schedule: SelectionSchedule.none),
      _at('2027-01-23', id: 3, hasApplied: false),
      _at('2027-01-23', id: 4, hasApplied: false, deadline: '2027-01-30'),
      _at(
        '2027-01-23',
        id: 5,
        schedule: SelectionSchedule({
          SelectionStep.interview: _on('2027-01-25'),
        }),
      ),
    ]..sort(CandidacyStanding.compare);
    expect(standings.map((each) => each.candidacy.postingId), [5, 4, 2, 3, 1]);
  });
}
