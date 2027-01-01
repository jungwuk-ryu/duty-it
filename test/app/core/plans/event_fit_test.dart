import 'dart:math';

import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/plans/event_fit.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_fit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// Noon on a Tuesday.
final _now = dutyTime('2026-12-08 12:00');
const _timing = DutyTiming(commuteMinutes: 40);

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
  offToo: (day) => offToo[day.toIso8601String().substring(0, 10)] ?? const [],
  others: _on(others),
);

List<OtherPlan>? Function(DateTime day) _on(List<OtherPlan>? others) =>
    (day) => others == null
    ? null
    : [
        for (final other in others)
          if (other.from.isBefore(day.add(const Duration(days: 1))) &&
              !other.to.isBefore(day))
            other,
      ];

/// `치과` on `2026-12-13 14:00` until `15:00`.
OtherPlan _other(String title, String from, String to) => (
  title: title,
  from: dutyTime(from),
  to: dutyTime('${from.split(' ').first} $to'),
  isAllDay: false,
);

DateTime _at(String text) =>
    DateTime.parse('${text.replaceFirst(' ', 'T')}:00+09:00');

/// `2026-12-12 10:00–12:00`, `2026-12-12 10:00`, `2026-12-12`, or with
/// another day at the end `2026-12-12 10:00–2026-12-14 17:00`.
Event _event(String text, {String type = 'CONFERENCE'}) {
  final parts = text.split('–');
  final first = parts.first;
  final day = first.split(' ').first;
  return Event(
    id: 1,
    title: '간호 학술대회',
    eventTypeCode: type,
    startAt: _at(first.contains(' ') ? first : '$first 00:00'),
    endAt: switch (parts.elementAtOrNull(1)) {
      null => null,
      final end when end.contains(' ') => _at(end),
      final end when end.contains('-') => _at('$end 23:59'),
      final end => _at('$day $end'),
    },
  );
}

/// What is said of each event: its kind, the line, and what else to know.
void _expectAll(
  Map<String, String?> expected, {
  PlanFit? fit,
  String type = 'CONFERENCE',
}) => expect({
  for (final text in expected.keys)
    text: switch (EventFit.of(_event(text, type: type), fit ?? _fit())) {
      final it? => '${it.kind.name}: ${[it.title, ...it.notes].join(' / ')}',
      null => null,
    },
}, expected);

void main() {
  test('a day off leaves room, whoever else is off is told too', () {
    _expectAll(
      {
        '2026-12-13 10:00–17:00': 'free: 오프라 갈 수 있어요 / 이다라님도 쉬어요',
        '2026-12-16 10:00–17:30': 'free: 연차라 갈 수 있어요',
        '2026-12-13–2026-12-13': 'free: 오프라 갈 수 있어요 / 이다라님도 쉬어요',
        // It is over late, and the day begins early.
        '2026-12-13 19:00–22:30':
            'free: 오프라 갈 수 있어요 / 이다라님도 쉬어요 / '
            '다음 날 데이라 05:20에 일어나요',
      },
      fit: _fit(
        offToo: {
          '2026-12-13': ['이다라'],
        },
      ),
    );
  });

  test('the hours of a shift are held against those of the event', () {
    _expectAll({
      '2026-12-14 10:00–12:00': 'clash: 데이 근무와 겹쳐요 / 근무 07:00–15:00',
      '2026-12-14 15:00–17:00':
          'near: 데이 끝나자마자예요 / 근무가 15:00에 끝나요 / 가는 시간을 봐 주세요',
      '2026-12-14 16:30–18:00':
          'near: 데이 끝나고 1시간 30분 뒤예요 / 근무가 15:00에 끝나요 / '
          '가는 시간을 봐 주세요',
      '2026-12-14 17:00–19:00': 'free: 데이 끝나고 갈 수 있어요 / 근무가 15:00에 끝나요',
      '2026-12-09 10:00–13:00': 'free: 이브닝 전에 갈 수 있어요 / 근무는 15:00부터예요',
      '2026-12-09 10:00–13:30':
          'near: 이브닝 1시간 30분 전에 끝나요 / 근무는 15:00부터예요 / '
          '가는 시간을 봐 주세요',
      '2026-12-09 10:00–14:30': 'clash: 이브닝 출근 시간과 겹쳐요 / 14:20에 출발해요',
      '2026-12-09 10:00–17:30': 'clash: 이브닝 근무와 겹쳐요 / 근무 15:00–23:00',
      '2026-12-17 13:00–14:00': 'clash: 교육과 겹쳐요 / 교육 09:00–17:00',
    });
  });

  test('without the way to work only the shift itself counts', () {
    _expectAll({
      '2026-12-09 10:00–14:30':
          'near: 이브닝 30분 전에 끝나요 / 근무는 15:00부터예요 / 가는 시간을 봐 주세요',
      '2026-12-09 10:00–15:00':
          'near: 끝나자마자 이브닝이에요 / 근무는 15:00부터예요 / 가는 시간을 봐 주세요',
    }, fit: _fit(timing: const DutyTiming()));
  });

  test('the sleep after a night is not for events', () {
    _expectAll({
      '2026-12-12 06:00–09:00': 'clash: 전날 나이트 근무와 겹쳐요 / 근무가 07:00에 끝나요',
      '2026-12-12 10:00–12:00': 'clash: 나이트 마치고 자는 시간이에요 / 14:00까지 자는 날이에요',
      '2026-12-12 15:00–18:00': 'free: 오프라 갈 수 있어요 / 나이트 마치고 14:00까지 자는 날이에요',
      '2026-12-12':
          'near: 나이트 마치고 쉬는 날이에요 / 14:00까지 자는 날이에요 / '
          '행사 시간은 적혀 있지 않아요',
    });
  });

  test('nothing is made up about hours that are not given', () {
    _expectAll({
      '2026-12-14–2026-12-14':
          'near: 데이 근무가 있는 날이에요 / 07:00–15:00 / 행사 시간은 적혀 있지 않아요',
      '2026-12-17': 'near: 교육이 있는 날이에요 / 09:00–17:00 / 행사 시간은 적혀 있지 않아요',
      '2026-12-09 10:00':
          'near: 이브닝 전에 시작해요 / 근무는 15:00부터예요 / '
          '언제 끝나는지는 적혀 있지 않아요',
      '2026-12-09 10:00–23:59':
          'near: 이브닝 전에 시작해요 / 근무는 15:00부터예요 / '
          '언제 끝나는지는 적혀 있지 않아요',
      // Hardly anything takes until a night begins.
      '2026-12-10 10:00': 'free: 나이트 전에 갈 수 있어요 / 근무는 23:00부터예요',
    });
  });

  test('several days are counted', () {
    _expectAll({
      '2026-12-12 15:00–2026-12-13 17:00':
          'free: 이틀 모두 쉬는 날이에요 / 다음 날 데이라 05:20에 일어나요',
      '2026-12-12 10:00–2026-12-13 17:00':
          'near: 이틀 모두 쉬는 날이에요 / 첫날은 나이트 마치고 14:00까지 자요',
      '2026-12-13 10:00–2026-12-15 17:00':
          'clash: 3일 중 2일이 근무예요 / 14일 데이, 15일 데이',
      '2026-12-14 09:00–2026-12-15 17:00': 'clash: 이틀 모두 근무예요',
      // The first shift is over by the time it begins.
      '2026-12-14 15:00–2026-12-15 17:00': 'clash: 이틀 중 하루가 근무예요 / 15일 데이',
      '2026-12-16 09:00–2026-12-18 17:00':
          'clash: 3일 중 하루가 근무예요 / 17일 교육 / 하루는 근무표가 아직 없어요',
    });
    _expectAll({
      '2026-12-17 09:00–2026-12-19 17:00':
          'near: 3일 중 2일은 근무표가 아직 없어요 / 나머지는 쉬는 날이에요',
    }, fit: _fit(roster: dutyRoster('2026-12-15', 'D D O')));
  });

  test('a day nobody knows of is open, or hoped for', () {
    _expectAll({
      '2026-12-18 10:00–17:30': 'open: 아직 근무를 적지 않은 날이에요',
      '2027-01-18 10:00–17:30': 'open: 1월 근무표가 아직 없어요',
      '2027-01-18–2027-01-19': 'open: 1월 근무표가 아직 없어요',
    });
    final hoping = _fit(
      roster: dutyRoster(
        '2026-12-01',
        'D D E E O O D E E N N O O D D V T',
        written: {
          for (final day in ['2027-01-18', '2027-01-19'])
            day: const DutyDay(wishedOff: true),
        },
      ),
    );
    _expectAll({
      '2027-01-18 10:00–17:30': 'wished: 희망 오프로 표시한 날이에요 / 오프가 되면 갈 수 있어요',
      '2027-01-18–2027-01-19': 'wished: 이틀 모두 희망 오프로 표시했어요 / 오프가 되면 갈 수 있어요',
      '2027-01-19–2027-01-20': 'open: 1월 근무표가 아직 없어요',
    }, fit: hoping);
  });

  test('a talk online is heard, from home', () {
    _expectAll({
      '2026-12-13 19:00–21:00': 'free: 오프라 들을 수 있어요',
      '2026-12-14 16:00–17:00': 'free: 데이 끝나고 들을 수 있어요 / 근무가 15:00에 끝나요',
      '2026-12-14 15:30–17:00': 'near: 데이 끝나고 30분 뒤예요 / 근무가 15:00에 끝나요',
      '2026-12-09 12:00–14:00': 'free: 이브닝 전에 들을 수 있어요 / 근무는 15:00부터예요',
      '2026-12-09 12:00–14:30': 'near: 이브닝 30분 전에 끝나요 / 근무는 15:00부터예요',
    }, type: 'WEBINAR');
  });

  test('through the night it belongs to the day it begins on', () {
    _expectAll({
      '2026-12-13 21:00–2026-12-14 08:00':
          'clash: 다음 날 데이 근무와 겹쳐요 / 근무는 07:00부터예요',
      '2026-12-13 21:00–2026-12-14 02:00':
          'near: 다음 날 데이 5시간 전에 끝나요 / 근무는 07:00부터예요',
      '2026-12-13 21:00–2026-12-14 00:00':
          'free: 오프라 갈 수 있어요 / 다음 날 데이라 05:20에 일어나요',
      '2026-12-15 21:00–2026-12-16 02:00':
          'free: 데이 끝나고 갈 수 있어요 / 근무가 15:00에 끝나요',
    });
  });

  test('duties without hours of their own are named as they are', () {
    final roster = dutyRoster(
      '2026-12-12',
      'C P G',
      types: const [
        DutyType(id: 'C', letter: 'C', name: '온콜', kind: DutyKind.call),
        DutyType(
          id: 'P',
          letter: '반',
          name: '반차',
          kind: DutyKind.leave,
          leaveQuarters: 2,
        ),
        DutyType(id: 'G', letter: 'G', name: 'G', kind: DutyKind.unknown),
      ],
    );
    _expectAll({
      '2026-12-12 10:00–12:00': 'near: 온콜 대기가 있는 날이에요',
      '2026-12-13 10:00–12:00': 'near: 반차를 쓰는 날이에요 / 일하는 시간과 겹치는지 봐 주세요',
      '2026-12-14 10:00–12:00': 'near: ‘G’ 근무가 있는 날이에요 / 무슨 근무인지 아직 몰라요',
      '2026-12-12 10:00–2026-12-13 12:00':
          'near: 12일 온콜, 13일 반차가 있어요 / 불려 가거나 일할 수 있어요',
    }, fit: _fit(roster: roster));
  });

  test('what else is on at the same time is in the way as well', () {
    final others = [_other('치과', '2026-12-13 14:00', '15:00')];
    _expectAll({
      '2026-12-13 10:00–17:00': 'clash: 같은 시간에 ‘치과’가 있어요 / 근무와는 겹치지 않아요',
      '2026-12-13 15:00–17:00': 'free: 오프라 갈 수 있어요 / 이날 ‘치과’가 있어요',
      '2026-12-13': 'free: 오프라 갈 수 있어요 / 이날 ‘치과’가 있어요',
      '2026-12-12 15:00–2026-12-13 17:00':
          'free: 이틀 모두 쉬는 날이에요 / 다음 날 데이라 05:20에 일어나요 / '
          '그동안 ‘치과’가 있어요',
      '2026-12-16 10:00–17:30': 'free: 연차라 갈 수 있어요',
    }, fit: _fit(others: others));
    // The duty matters more, and what is on is told besides.
    _expectAll({
      '2026-12-14 10:00–12:00':
          'clash: 데이 근무와 겹쳐요 / 근무 07:00–15:00 / 같은 시간에 ‘은행’이 있어요',
    }, fit: _fit(others: [_other('은행', '2026-12-14 11:00', '11:30')]));
  });

  test('somebody without duties hears of their own appointments', () {
    PlanFit student(List<OtherPlan>? others) =>
        PlanFit(now: _now, others: _on(others));
    _expectAll({
      '2026-12-13 10:00–17:00': 'clash: 같은 시간에 ‘치과’가 있어요',
      '2026-12-13 16:00–17:00': 'near: 이날 ‘치과’가 있어요',
      '2026-12-14 10:00–17:00': 'free: 이날은 다른 일정이 없어요',
      '2026-12-15–2026-12-16': 'free: 그동안 다른 일정이 없어요',
      '2026-12-05 21:00–23:00': null,
    }, fit: student([_other('치과', '2026-12-13 14:00', '15:00')]));
    // Nobody knows whether they have time.
    _expectAll({'2026-12-13 10:00–17:00': null}, fit: student(null));
  });

  test(
    'nothing is said of what is over, has no date or never seems to end',
    () {
      _expectAll({
        '2026-12-05 21:00–23:00': null,
        '2026-12-08 11:00–13:00': null,
        '2026-12-07–2026-12-12': null,
        '2026-12-13 10:00–2026-12-30 13:00': null,
      });
      // A week still has its days counted.
      expect(EventFit.of(_event('2026-12-12–2026-12-18'), _fit()), isNotNull);
      expect(EventFit.of(const Event(id: 1), _fit()), isNull);
      expect(
        EventFit.of(_event('2026-12-13 10:00'), PlanFit(now: _now)),
        isNull,
        reason: 'somebody without duties',
      );
    },
  );

  test('an end that says nothing is not taken for one', () {
    Plan? planOf(String text) => EventFit.planOf(_event(text));
    expect(planOf('2026-12-13 10:00–23:59')!.end, isNull);
    expect(planOf('2026-12-13 10:00–09:00')!.end, isNull);
    expect(planOf('2026-12-13')!.isAllDay, isTrue);
    expect(planOf('2026-12-13–2026-12-14')!.nights, 1);
    // An early morning in Korea is an afternoon somewhere else.
    expect(planOf('2026-12-13 00:00–08:00')!.start, 0);
    expect(planOf('2026-12-13 18:00–2026-12-14 00:00')!.end, 24 * 60);
  });

  test('a list has shorter words for some', () {
    String? brief(String text) => EventFit.of(_event(text), _fit())?.brief;
    expect(brief('2026-12-13 10:00–17:00'), '오프 · 갈 수 있어요');
    expect(brief('2026-12-14–2026-12-14'), '데이 근무 날이에요');
    expect(brief('2026-12-12 10:00–12:00'), '나이트 뒤 자는 시간이에요');
    expect(brief('2026-12-14 10:00–12:00'), isNull);
  });

  test('whatever comes, it agrees with what appointments are told', () {
    final random = Random(8);
    const ids = ['D', 'E', 'N', 'O', 'V', 'T', '-'];
    for (var i = 0; i < 4000; i++) {
      final roster = dutyRoster(
        '2026-12-01',
        [for (var d = 0; d < 40; d++) ids[random.nextInt(ids.length)]]
            .join(' '),
      );
      final fit = _fit(
        roster: roster,
        timing: random.nextBool() ? _timing : const DutyTiming(),
      );
      final start = _at('2026-12-08 12:00')
          .add(Duration(minutes: 10 * random.nextInt(25 * 144)));
      final event = Event(
        id: i,
        title: '행사',
        eventTypeCode: random.nextInt(4) == 0 ? 'WEBINAR' : 'SEMINAR',
        startAt: start,
        endAt: random.nextInt(4) == 0
            ? null
            : start.add(Duration(minutes: 10 * random.nextInt(9 * 144))),
      );
      final it = EventFit.of(event, fit);
      if (it == null) continue;
      expect(it.title, isNotEmpty);
      expect(it.notes.toSet(), hasLength(it.notes.length), reason: '$it');
      if (it.kind == EventFitKind.free && it.plan.nights == 0) {
        expect(fit.collides(it.plan), isFalse, reason: '$it ${it.plan}');
      }
      if (it.plan.nights == 0 &&
          event.eventTypeCode != 'WEBINAR' &&
          fit.collides(it.plan)) {
        expect(it.kind, EventFitKind.clash, reason: '$it ${it.plan}');
      }
    }
  });
}
