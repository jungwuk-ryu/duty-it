import 'dart:math';

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_draft.dart';
import 'package:duty_it/app/core/plans/plan_fit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// Noon on a Tuesday.
final _now = dutyTime('2026-12-08 12:00');
const _timing = DutyTiming(commuteMinutes: 40);

/// The first two weeks of December: Tuesday the 8th is an evening.
///
/// ```
///  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16 17 18
///  D  D  E  E  O  O  D  E  E  N  N  O  O  D  D  V  T  -
/// ```
final _roster = dutyRoster('2026-12-01', 'D D E E O O D E E N N O O D D V T');

PlanFit _fit({
  DutyRoster? roster,
  DutyTiming timing = _timing,
  Map<String, List<String>> offToo = const {},
  List<OtherPlan>? others,
}) => PlanFit(
  now: _now,
  roster: roster ?? _roster,
  timing: timing,
  offToo: (day) => offToo[_iso(day)] ?? const [],
  others: (day) => [
    for (final other in others ?? const <OtherPlan>[])
      if (!DutyRoster.dayAfter(day).isBefore(other.from) &&
          other.to.isAfter(day) &&
          other.from.isBefore(DutyRoster.dayAfter(day)))
        other,
  ],
);

String _iso(DateTime day) => day.toIso8601String().substring(0, 10);

/// `2026-12-12 19:00`, `2026-12-12 19:00–21:00`, `2026-12-12`.
Plan _plan(String text, {int nights = 0}) {
  final [day, ...rest] = text.split(' ');
  final times = [
    for (final time in rest.isEmpty ? <String>[] : rest.single.split('–'))
      if (time.split(':') case [final hour, final minute])
        int.parse(hour) * 60 + int.parse(minute),
  ];
  return Plan(
    title: '모임',
    day: dutyDate(day),
    nights: nights,
    start: times.firstOrNull,
    end: times.length > 1 ? times[1] : null,
  );
}

/// What is said of each plan, a `!` in front of what needs a second look.
Map<String, String> _said(PlanFit fit, Iterable<String> plans) => {
  for (final text in plans)
    text: [
      for (final note in fit.notesOn(_plan(text)))
        '${note.isCareful ? '! ' : ''}${note.text}',
    ].join(' / '),
};

void _expectAll(PlanFit fit, Map<String, String> expected) =>
    expect(_said(fit, expected.keys), expected);

OtherPlan _other(
  String title,
  String from,
  String to, {
  bool isAllDay = false,
}) =>
    (title: title, from: dutyTime(from), to: dutyTime(to), isAllDay: isAllDay);

void main() {
  test('says what a day without a time holds', () {
    _expectAll(_fit(), {
      '2026-12-14': '데이 근무가 있는 날이에요 · 07:00–15:00',
      '2026-12-10': '나이트 근무가 있는 날이에요 · 23:00–07:00',
      '2026-12-17': '교육이 있는 날이에요 · 09:00–17:00',
      '2026-12-13': '오프예요',
      '2026-12-16': '연차예요',
      '2026-12-12': '나이트 마치고 14:00까지 자는 날이에요',
      '2026-12-18': '아직 근무를 적지 않은 날이에요',
      '2027-01-08': '1월 근무표가 아직 없어요',
    });
  });

  test('sees what is on at the same time', () {
    _expectAll(_fit(), {
      '2026-12-14 07:00': '! 데이 근무와 겹쳐요 · 07:00–15:00',
      '2026-12-14 14:59': '! 데이 근무와 겹쳐요 · 07:00–15:00',
      '2026-12-14 06:00–08:00': '! 데이 근무와 겹쳐요 · 07:00–15:00',
      '2026-12-17 10:00': '! 교육과 겹쳐요 · 09:00–17:00',
      // The night of the day before, and the one that begins in the evening.
      '2026-12-12 06:30': '! 전날 나이트 근무와 겹쳐요 · 07:00에 끝나요',
      '2026-12-11 23:30': '! 나이트 근무와 겹쳐요 · 23:00–07:00',
      // On into the duty of the next day.
      '2026-12-13 22:00–32:00':
          '! 다음 날 데이 근무와 겹쳐요 · 07:00에 시작해요 / 다음 날 데이라 05:20에 일어나요',
    });
  });

  test('promises to look again once there is a roster', () {
    _expectAll(_fit(), {
      '2027-01-08 14:00': '1월 근무표가 아직 없어요 · 나오면 겹치는지 알려드려요',
      // Whole days are not told of, and this month is there already.
      '2027-01-08': '1월 근무표가 아직 없어요',
      '2026-12-18 14:00': '아직 근무를 적지 않은 날이에요',
    });
  });

  test('leaves the sleep after a night alone', () {
    _expectAll(_fit(), {
      '2026-12-12 10:00': '! 나이트 마치고 14:00까지 자는 날이에요',
      '2026-12-12 13:59': '! 나이트 마치고 14:00까지 자는 날이에요',
      '2026-12-12 14:00': '오프예요',
      // Between two nights as well.
      '2026-12-11 11:00': '! 나이트 마치고 14:00까지 자는 날이에요',
      '2026-12-11 15:00': '나이트 출근 전이에요 · 22:20에 출발해요',
    });
  });

  test('says when one has to leave for work', () {
    _expectAll(_fit(), {
      '2026-12-09 10:00': '이브닝 출근 전이에요 · 14:20에 출발해요',
      '2026-12-09 12:20': '이브닝 출근 전이에요 · 14:20에 출발해요',
      '2026-12-09 12:21': '! 이브닝 출근까지 1시간 59분 있어요 · 14:20에 출발해요',
      // It is said to be over in time.
      '2026-12-09 13:00–14:00': '이브닝 출근 전이에요 · 14:20에 출발해요',
      '2026-12-09 13:00–14:30': '! 이브닝 출근 시간과 겹쳐요 · 14:20에 출발해요',
      '2026-12-09 14:20': '! 이브닝 출근 시간과 겹쳐요 · 14:20에 출발해요',
      '2026-12-17 08:20': '! 교육 가는 시간과 겹쳐요 · 08:20에 출발해요',
      '2026-12-17 06:00': '교육 전이에요 · 08:20에 출발해요',
    });
  });

  test('makes up no time to leave where the way is not known', () {
    _expectAll(_fit(timing: const DutyTiming()), {
      '2026-12-09 10:00': '이브닝 출근 전이에요 · 15:00에 시작해요',
      '2026-12-09 13:30': '! 이브닝 출근까지 1시간 30분 있어요 · 15:00에 시작해요',
      '2026-12-13 20:00': '오프예요 / 다음 날 데이가 07:00에 시작해요',
    });
  });

  test('says how long after work it is', () {
    _expectAll(_fit(), {
      '2026-12-15 19:00': '데이 끝나고 4시간 뒤예요',
      '2026-12-15 15:40': '데이 끝나고 40분 뒤예요',
      '2026-12-15 15:30': '! 데이 끝나고 30분 뒤예요',
      '2026-12-15 15:00': '! 데이 끝나자마자예요',
      '2026-12-09 23:30': '! 이브닝 끝나고 30분 뒤예요',
    });
  });

  test('thinks of the morning after', () {
    _expectAll(_fit(), {
      '2026-12-13 19:00': '오프예요',
      '2026-12-13 20:00': '오프예요 / 다음 날 데이라 05:20에 일어나요',
      '2026-12-13 19:00–22:00': '오프예요 / 다음 날 데이라 05:20에 일어나요',
      '2026-12-14 21:00': '데이 끝나고 6시간 뒤예요 / 다음 날 데이라 05:20에 일어나요',
      // An evening duty leaves the morning for sleeping in.
      '2026-12-07 21:00': '지난 날이에요',
      '2026-12-08 23:50': '이브닝 끝나고 50분 뒤예요',
      // Education begins at nine.
      '2026-12-16 21:00': '연차예요 / 다음 날 교육이라 07:20에 일어나요',
    });
  });

  test('names the friends who are off as well', () {
    _expectAll(
      _fit(
        offToo: {
          '2026-12-12': ['김가나'],
          '2026-12-13': ['김가나', '이다라'],
          '2026-12-16': ['김가나', '이다라', '최나라'],
          '2026-12-14': ['김가나'],
        },
      ),
      {
        '2026-12-12 18:00': '오프예요 · 김가나님도 쉬어요',
        '2026-12-13': '오프예요 · 김가나님과 이다라님도 쉬어요',
        '2026-12-16 12:00': '연차예요 · 김가나님 외 2명도 쉬어요',
        '2026-12-14': '데이 근무가 있는 날이에요 · 07:00–15:00',
        // Asleep in the morning nobody is off with anybody.
        '2026-12-12 09:00': '! 나이트 마치고 14:00까지 자는 날이에요',
      },
    );
  });

  test('promises nothing for duties it does not know well', () {
    final roster = dutyRoster(
      '2026-12-10',
      'hf call call2 X w O',
      types: const [
        DutyType(
          id: 'call',
          letter: '콜',
          name: '콜',
          kind: DutyKind.call,
          startMinute: 18 * 60,
          endMinute: 8 * 60,
        ),
        DutyType(id: 'call2', letter: '대', name: '콜 대기', kind: DutyKind.call),
        DutyType(id: 'w', letter: '주', name: '주간근무', kind: DutyKind.day),
      ],
    );
    _expectAll(_fit(roster: roster), {
      '2026-12-10 19:00': '반차예요 · 일하는 시간과 겹치는지 봐 주세요',
      '2026-12-11 19:00': '! 콜 대기 시간이에요 · 불려 나갈 수 있어요',
      '2026-12-11 12:00': '콜 대기가 있는 날이에요 · 18:00–08:00',
      '2026-12-12 07:00': '! 콜 대기 시간이에요 · 불려 나갈 수 있어요',
      '2026-12-12 12:00': '콜 대기가 있는 날이에요',
      '2026-12-13 12:00': '‘?’ 근무가 있는 날이에요 · 무슨 근무인지 아직 몰라요',
      '2026-12-14 12:00': '주간근무가 있는 날이에요 · 시간은 적혀 있지 않아요',
      '2026-12-15 12:00': '오프예요',
    });
  });

  test('says of what is over that it is over', () {
    _expectAll(_fit(), {
      '2026-12-07': '지난 날이에요',
      '2026-12-07 23:00': '지난 날이에요',
      '2026-12-08 11:59': '이미 지난 시간이에요',
      '2026-12-08': '이브닝 근무가 있는 날이에요 · 15:00–23:00',
    });
    expect(
      _fit().notesOn(_plan('2026-12-07', nights: 2)).single.text,
      '이미 시작한 일정이에요',
    );
  });

  group('several days', () {
    String said(String text, int nights, {DutyRoster? roster}) => [
      for (final note in _fit(
        roster: roster,
      ).notesOn(_plan(text, nights: nights)))
        '${note.isCareful ? '! ' : ''}${note.text}',
    ].join(' / ');

    test('that are all off', () {
      expect(said('2026-12-12', 1), '이틀 모두 쉬는 날이에요 / 첫날은 나이트 마치고 14:00까지 자요');
      expect(
        said('2026-12-12 09:00', 1),
        '이틀 모두 쉬는 날이에요 / ! 첫날은 나이트 마치고 14:00까지 자요',
      );
      expect(
        said('2026-12-12 15:00', 1),
        '이틀 모두 쉬는 날이에요 / 다음 날 데이라 05:20에 일어나요',
      );
    });

    test('with duties among them', () {
      expect(said('2026-12-13', 1), '! 14일 데이 근무가 있어요');
      expect(said('2026-12-13', 2), '! 14일 데이, 15일 데이 근무가 있어요');
      expect(said('2026-12-08', 6), '! 8일 이브닝, 9일 이브닝 등 근무가 5일 있어요');
      expect(said('2026-12-16', 1), '! 17일 교육이 있어요');
    });

    test('that begin after work and end before it', () {
      final roster = dutyRoster('2026-12-10', 'D O O E');
      expect(said('2026-12-10 16:00', 2, roster: roster), '3일 모두 쉬는 날이에요');
      expect(said('2026-12-10 14:00', 2, roster: roster), '! 10일 데이 근무가 있어요');
      expect(
        said('2026-12-11 09:00–12:00', 2, roster: roster),
        '3일 모두 쉬는 날이에요',
      );
      expect(
        said('2026-12-11 09:00–18:00', 2, roster: roster),
        '! 13일 이브닝 근무가 있어요',
      );
    });

    test('that nobody knows the duties of', () {
      expect(said('2027-01-08', 2), '근무표가 아직 없는 날이 있어요');
      expect(said('2026-12-16', 2), '! 17일 교육이 있어요 / 18일은 근무표가 아직 없어요');
      expect(
        said('2026-12-10', 1, roster: dutyRoster('2026-12-10', 'O hf')),
        '11일 반차예요',
      );
    });
  });

  group('beside what else is in the calendar', () {
    final others = [
      _other('치과', '2026-12-13 14:00', '2026-12-13 15:00'),
      _other('김장', '2026-12-13 00:00', '2026-12-14 00:00', isAllDay: true),
      _other('아주아주 긴 이름을 가진 정기 모임', '2026-12-12 16:00', '2026-12-12 16:00'),
    ];

    test('for somebody with duties, only what is on at the same time', () {
      _expectAll(_fit(others: others), {
        '2026-12-13 13:30': '오프예요 / ! 같은 시간에 ‘치과’가 있어요',
        '2026-12-13 13:00': '오프예요',
        '2026-12-13 15:00': '오프예요',
        '2026-12-13 13:00–14:01': '오프예요 / ! 같은 시간에 ‘치과’가 있어요',
        '2026-12-13': '오프예요',
        '2026-12-12 16:00': '오프예요 / ! 같은 시간에 ‘아주아주 긴 이름을 가진…’이 있어요',
      });
    });

    PlanFit student({List<OtherPlan>? others}) => PlanFit(
      now: _now,
      others: (day) => others
          ?.where(
            (other) =>
                other.from.isBefore(DutyRoster.dayAfter(day)) &&
                (other.to.isAfter(day) || other.from == day),
          )
          .toList(),
    );

    test('for somebody without duties, all of the day', () {
      final fit = student(others: others);
      _expectAll(fit, {
        '2026-12-13 14:30': '! 같은 시간에 ‘치과’가 있어요',
        '2026-12-13 18:00': '이날 ‘치과’가 있어요 · 모두 2개',
        '2026-12-13': '이날 ‘치과’가 있어요 · 모두 2개',
        '2026-12-14': '이날은 다른 일정이 없어요',
        '2026-12-25': '성탄절이에요 · 다른 일정이 없어요',
      });
      expect(
        fit.notesOn(_plan('2026-12-11', nights: 2)).single.text,
        '그동안 ‘아주아주 긴 이름을 가진…’이 있어요 · 모두 3개',
      );
      expect(
        fit.notesOn(_plan('2026-12-15', nights: 2)).single.text,
        '그동안 다른 일정이 없어요',
      );
    });

    test('says nothing of a day it cannot look into', () {
      expect(student().notesOn(_plan('2026-12-13')), isEmpty);
      expect(student().notesOn(_plan('2026-12-13 18:00')), isEmpty);
    });
  });

  group('the hours to choose from', () {
    List<String> on(String iso, {PlanFit? fit}) => [
      for (final (:label, :minute) in (fit ?? _fit()).timesOn(dutyDate(iso)))
        '$label ${minute ~/ 60}:${(minute % 60).toString().padLeft(2, '0')}',
    ];

    test('keep clear of work, the way there and sleep', () {
      expect(on('2026-12-13'), [
        '오전 10:00',
        '점심 12:00',
        '오후 15:00',
        '저녁 19:00',
      ]);
      // Done at 15:00, home at 15:40, ready at 16:00.
      expect(on('2026-12-14'), ['퇴근 뒤 16:00', '저녁 19:00']);
      // Leaving at 14:20.
      expect(on('2026-12-09'), ['오전 10:00', '점심 12:00']);
      // Up at 14:00.
      expect(on('2026-12-12'), ['일어난 뒤 15:00', '저녁 19:00']);
      expect(on('2026-12-11'), ['일어난 뒤 15:00', '저녁 19:00']);
      // The first night: leaving at 22:20.
      expect(on('2026-12-10'), [
        '오전 10:00',
        '점심 12:00',
        '오후 15:00',
        '저녁 19:00',
      ]);
      expect(on('2026-12-17'), ['퇴근 뒤 18:00']);
    });

    test('are still to come', () {
      expect(on('2026-12-08'), ['점심 12:00']);
      expect(on('2026-12-07'), isEmpty);
    });

    test('are the usual ones for somebody without duties', () {
      expect(on('2026-12-09', fit: PlanFit(now: _now)), [
        '오전 10:00',
        '점심 12:00',
        '오후 15:00',
        '저녁 19:00',
      ]);
    });

    test('are all said to fit', () {
      final fit = _fit();
      for (var i = 0; i < 24; i++) {
        final day = DutyRoster.dayAfter(dutyDate('2026-12-08'), i);
        for (final (label: _, :minute) in fit.timesOn(day)) {
          final notes = fit.notesOn(Plan(title: 'x', day: day, start: minute));
          expect(notes.where((note) => note.isCareful), isEmpty);
        }
      }
    });
  });

  test('takes ‘8시’ for the evening where one works in the morning', () {
    int? start(String iso, String text) {
      final fit = _fit();
      return PlanDraft.on(
        dutyDate(iso),
        today: dutyDate('2026-12-08'),
      ).write(text).plan(collides: fit.collides).start;
    }

    expect(start('2026-12-14', '8시 모임'), 20 * 60);
    expect(start('2026-12-13', '8시 모임'), 8 * 60);
    expect(start('2026-12-12', '9시 모임'), 21 * 60, reason: 'asleep at nine');
    // On the way to the night in the evening.
    expect(start('2026-12-10', '밤 10시 반 모임'), 22 * 60 + 30);
  });

  test('has something to say of any plan on any roster', () {
    final random = Random(8);
    const ids = ['D', 'E', 'N', 'T', 'O', 'V', 'hf', 'sk', '-', 'zz'];
    for (var i = 0; i < 4000; i++) {
      final fit = _fit(
        roster: dutyRoster(
          '2026-12-07',
          [for (var d = 0; d < 9; d++) ids[random.nextInt(ids.length)]]
              .join(' '),
        ),
        timing: random.nextBool() ? _timing : const DutyTiming(),
      );
      final start = random.nextBool() ? random.nextInt(24 * 60) : null;
      final plan = Plan(
        title: '모임',
        day: DutyRoster.dayAfter(dutyDate('2026-12-08'), random.nextInt(6)),
        nights: random.nextInt(3),
        start: start,
        end: start != null && random.nextBool()
            ? start + 1 + random.nextInt(300)
            : null,
      );
      final notes = fit.notesOn(plan);
      expect(notes.length, inInclusiveRange(1, 2), reason: '$plan');
      for (final note in notes) {
        expect(note.text, isNot(contains('null')));
        expect(note.text, isNot(contains('-')));
      }
      if (plan.nights == 0 && fit.collides(plan) && !plan.from.isBefore(_now)) {
        expect(notes.first.isCareful, isTrue, reason: '$plan $notes');
      }
    }
  });
}
