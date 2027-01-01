import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_ribbon.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// From Monday the 7th: two days, three nights, three days off, a day.
final _roster = dutyRoster('2026-12-07', 'D D N N N O O O D');
const _known = DutyTiming(commuteMinutes: 40);

DutyNow _at(String time, {DutyRoster? roster, DutyTiming timing = _known}) =>
    DutyNow.at(dutyTime(time), roster ?? _roster, timing: timing);

extension on DutyNow {
  List<String> get texts => [for (final hint in hints) hint.text];
}

void main() {
  group('during a shift', () {
    test('counts down to its end', () {
      final now = _at('2026-12-07 09:00');
      expect(now.moment, DutyMoment.working);
      expect(now.title, '데이 근무 중');
      expect(now.eyebrow, '12월 7일 (월)');
      expect(now.detail, '07:00 – 15:00');
      expect(now.countdownLabel, '퇴근까지');
      expect(now.minutesLeft(dutyTime('2026-12-07 09:00')), 6 * 60);
      expect(now.texts, ['15:00 인계', '식사 못 했어요']);
    });

    test('tells a night how far it has come', () {
      final now = _at('2026-12-10 23:30');
      expect(now.title, '나이트 근무 중');
      expect(now.eyebrow, '나이트 3연속 중 2일차');
      expect(now.texts.take(3), ['02–06시 졸음 고비', '카페인은 02시까지', '07:00 인계']);
      expect(_at('2026-12-11 03:00').texts.take(2), [
        '지금이 졸음 고비예요 · 06시까지',
        '카페인 마감 지났어요',
      ]);
      // The day it started on goes on being its day past midnight.
      expect(_at('2026-12-11 03:00').eyebrow, '나이트 3연속 중 2일차');
      expect(_at('2026-12-11 06:30').texts.first, '카페인 마감 지났어요');
    });

    test('names a holiday and what was written down', () {
      final roster = dutyRoster(
        '2026-12-25',
        'D',
        written: const {'2026-12-25': DutyDay(mealSkipped: true)},
      );
      final now = _at('2026-12-25 09:00', roster: roster);
      expect(now.eyebrow, '12월 25일 (금) · 성탄절');
      expect(now.texts, ['휴일 근무', '15:00 인계', '식사 못 함 기록됨']);
      expect(now.hints.last.done, isTrue);
    });

    test('does not say 근무 twice', () {
      const mid = DutyType(
        id: 'm',
        letter: 'M',
        name: '중간 근무',
        kind: DutyKind.day,
      );
      expect(DutyNow.workName(mid), '중간 근무');
      expect(DutyNow.workName(DutyType.builtIn.first), '데이 근무');
    });
  });

  group('the diary', () {
    DutyNow after(String time, {Set<String> written = const {}}) => DutyNow.at(
      dutyTime(time),
      _roster,
      timing: _known,
      wroteOn: (day) => written.any((iso) => dutyDate(iso) == day),
    );
    Iterable<String> asked(DutyNow now) => [
      for (final line in now.hints)
        if (line.hint == DutyHint.diary) line.text,
    ];

    test('has a line to add once a duty is over', () {
      expect(asked(after('2026-12-10 07:30')), ['일지 한 줄']);
      expect(asked(after('2026-12-10 07:30', written: {'2026-12-09'})), [
        '일지 이어 쓰기',
      ]);
      // It comes after what is only asked for right after the duty.
      expect(after('2026-12-10 07:30').texts.last, '일지 한 줄');
      expect(asked(after('2026-12-09 23:30')), isEmpty);
    });

    test('is asked for while there is none for the duty of the day', () {
      expect(asked(after('2026-12-15 18:00')), ['일지 한 줄']);
      expect(
        asked(after('2026-12-15 18:00', written: {'2026-12-15'})),
        isEmpty,
      );
      expect(asked(after('2026-12-16 09:00')), isEmpty);
      // Asleep after a night, nobody is asked for anything.
      expect(asked(after('2026-12-10 12:00')), isEmpty);
    });

    test('is not asked for where there is none', () {
      expect(asked(_at('2026-12-10 07:30')), isEmpty);
    });
  });

  group('after a night', () {
    test('asks for the time of leaving, then lets one sleep', () {
      final leaving = _at('2026-12-10 07:40');
      expect(leaving.moment, DutyMoment.sleeping);
      expect(leaving.title, '수고했어요');
      expect(leaving.texts, ['퇴근 07:40 · 초과 40분 기록', '식사 못 했어요']);
      expect(leaving.detail, '다음은 오늘 밤 나이트 23:00');
      expect(leaving.endedJustNow!.day, dutyDate('2026-12-09'));
      expect(_at('2026-12-10 07:03').texts.first, '정시 퇴근 기록');

      final asleep = _at('2026-12-10 11:00');
      expect(asleep.title, '지금은 자는 시간');
      expect(asleep.eyebrow, '나이트 뒤 08:00–14:00');
      expect(asleep.hints, isEmpty);
    });

    test('says so once it is written down', () {
      final roster = dutyRoster(
        '2026-12-09',
        'N O',
        written: const {'2026-12-09': DutyDay(overtimeMinutes: 40)},
      );
      final now = _at('2026-12-10 07:50', roster: roster);
      expect(now.hints.first, (
        hint: DutyHint.logLeaving,
        text: '초과 40분 기록됨',
        done: true,
      ));
    });

    test('is up in time for the evening of the same day', () {
      final roster = dutyRoster('2026-12-09', 'N E');
      final asleep = _at('2026-12-10 12:00', roster: roster);
      expect(asleep.moment, DutyMoment.sleeping);
      expect(asleep.eyebrow, '나이트 뒤 08:00–13:20');
      final up = _at('2026-12-10 13:20', roster: roster);
      expect(up.moment, DutyMoment.beforeShift);
      final sleep = DutyRibbon.at(
        dutyTime('2026-12-10 09:00'),
        roster,
        timing: _known,
      ).spans.firstWhere((span) => span.use == RibbonUse.sleep);
      expect(sleep.to, dutyTime('2026-12-10 13:20'));
    });

    test('knows of no sleep when the next shift is too soon', () {
      final roster = dutyRoster('2026-12-09', 'N D');
      final now = _at('2026-12-10 07:00', roster: roster);
      expect(now.moment, DutyMoment.working);
      final evening = dutyRoster(
        '2026-12-09',
        'N x',
        types: const [
          DutyType(
            id: 'x',
            letter: 'M',
            name: '중간 근무',
            kind: DutyKind.day,
            startMinute: 13 * 60,
            endMinute: 21 * 60,
          ),
        ],
      );
      final before = _at('2026-12-10 10:00', roster: evening);
      expect(before.moment, DutyMoment.beforeShift);
      expect(before.eyebrow, '휴식 6시간 · 권장 11시간보다 짧아요');
      expect(before.gap!.rest, const Duration(hours: 6));
    });
  });

  group('before a shift', () {
    test('counts to leaving home, then to the start', () {
      final evening = _at('2026-12-07 21:00');
      expect(evening.moment, DutyMoment.beforeShift);
      expect(evening.title, '내일 데이');
      expect(evening.countdownLabel, '출발까지');
      expect(evening.countdownTo, dutyTime('2026-12-08 06:20'));
      expect(evening.texts, ['05:20 기상', '21:50에 누우면 7시간 30분', '06:20 출발']);
      final late = _at('2026-12-07 23:20');
      expect(late.texts, ['05:20 기상', '지금 자면 6시간', '06:20 출발']);

      final onTheWay = _at('2026-12-08 06:30');
      expect(onTheWay.title, '오늘 데이');
      expect(onTheWay.countdownLabel, '시작까지');
      expect(onTheWay.countdownTo, dutyTime('2026-12-08 07:00'));
      expect(onTheWay.texts, ['06:20 출발']);
    });

    test('makes up no time to leave when the way there is unknown', () {
      final now = _at('2026-12-07 21:00', timing: const DutyTiming());
      expect(now.countdownLabel, '시작까지');
      expect(now.countdownTo, dutyTime('2026-12-08 07:00'));
      expect(now.texts, ['출발 시각 맞추기']);
    });

    test('gives a nap before the first night only', () {
      final first = _at('2026-12-09 12:00');
      expect(first.title, '오늘 밤 나이트');
      expect(first.eyebrow, '나이트 3연속 중 1일차');
      // Out at 22:20, up at 19:30 at the latest, and down 90 minutes earlier.
      expect(first.texts, ['18:00 낮잠 90분', '22:20 출발', '카페인은 02시까지']);
      final second = _at('2026-12-10 18:00');
      expect(second.texts, ['22:20 출발', '카페인은 02시까지']);
    });

    test('warns of too little rest', () {
      final roster = dutyRoster('2026-12-07', 'E D');
      final now = _at('2026-12-07 23:10', roster: roster);
      expect(now.eyebrow, '휴식 8시간 · 권장 11시간보다 짧아요');
      expect(now.gap!.reason, ShortRest.underElevenHours);
      expect(now.texts.first, '퇴근 23:10 · 초과 10분 기록');
      // Not home yet, so it does not say how long there is to sleep now.
      expect(now.texts, isNot(contains(startsWith('지금 자면'))));
    });
  });

  group('with time off', () {
    test('counts to the next shift', () {
      final now = _at('2026-12-13 12:00');
      expect(now.moment, DutyMoment.free);
      expect(now.title, '오늘은 오프');
      expect(now.eyebrow, '쓰옾 3일 중 2일차');
      expect(now.detail, '다음 근무 모레 데이 07:00');
      expect(now.countdownLabel, '다음 근무까지');
    });

    test('knows a morning after a night is for sleep', () {
      expect(_at('2026-12-12 15:00').eyebrow, '나이트 회복일 · 오후부터 내 시간');
    });

    test('says when the day is done', () {
      final now = _at(
        '2026-12-07 15:20',
        roster: dutyRoster('2026-12-07', 'D O'),
      );
      expect(now.title, '오늘 근무 끝');
      expect(now.texts, ['퇴근 15:20 · 초과 20분 기록', '식사 못 했어요']);
      expect(now.detail, '다음 근무 미정');
      expect(now.countdownTo, isNull);
      expect(now.minutesLeft(dutyTime('2026-12-07 15:20')), isNull);
    });

    test('says nothing is entered rather than calling it a day off', () {
      final now = _at('2026-12-20 12:00');
      expect(now.type, isNull);
      expect(now.title, '오늘은 비어 있어요');
      expect(now.hasShiftAhead, isFalse);
    });

    test('names a standby, a leave and a letter nobody explained', () {
      final roster = dutyRoster(
        '2026-12-01',
        'c1 V zz9',
        types: const [
          DutyType(
            id: 'c1',
            letter: '콜',
            name: '콜 대기',
            kind: DutyKind.call,
            startMinute: 18 * 60,
            endMinute: 8 * 60,
          ),
        ],
      );
      final standby = _at('2026-12-01 20:00', roster: roster);
      expect(standby.title, '오늘은 콜 대기');
      expect(standby.eyebrow, '12월 1일 (화) · 대기 18:00–08:00');
      expect(_at('2026-12-02 12:00', roster: roster).title, '오늘은 연차');
      final unknown = _at('2026-12-03 12:00', roster: roster);
      expect(unknown.title, '오늘은 ‘?’');
      expect(unknown.eyebrow, '아직 모르는 글자예요');
    });
  });

  test('counts a minute that has begun', () {
    final now = _at('2026-12-07 09:00');
    expect(now.minutesLeft(DateTime.utc(2026, 12, 7, 14, 59, 30)), 1);
    expect(now.minutesLeft(DateTime.utc(2026, 12, 7, 14, 59)), 1);
    expect(now.minutesLeft(DateTime.utc(2026, 12, 7, 15, 0, 1)), 0);
  });

  group('the day ahead as a strip', () {
    List<String> spans(DutyRibbon ribbon) => [
      for (final span in ribbon.spans)
        '${span.use.name} ${span.from.hour}:${span.from.minute}'
            '-${span.to.hour}:${span.to.minute}',
    ];

    test('starts an hour ago and lasts a day', () {
      final ribbon = DutyRibbon.at(dutyTime('2026-12-07 00:20'), _roster);
      expect(ribbon.from, dutyTime('2026-12-06 23:00'));
      expect(ribbon.to, dutyTime('2026-12-07 23:00'));
      expect(ribbon.at(dutyTime('2026-12-07 11:00')), 0.5);
      // Without the way to work there is only the shift itself.
      expect(spans(ribbon), ['duty 7:0-15:0']);
    });

    test('has the sleep and the way there around a shift', () {
      final ribbon = DutyRibbon.at(
        dutyTime('2026-12-07 21:10'),
        _roster,
        timing: _known,
      );
      expect(spans(ribbon), [
        'commute 6:20-7:0',
        'commute 15:0-15:40',
        'sleep 21:50-5:20',
        'duty 7:0-15:0',
      ]);
      // A nap before the first night of the 9th.
      final next = DutyRibbon.at(
        dutyTime('2026-12-09 12:00'),
        _roster,
        timing: _known,
      );
      expect(spans(next), contains('nap 18:0-19:30'));
    });

    test('marks a night cut short', () {
      final ribbon = DutyRibbon.at(
        dutyTime('2026-12-07 22:10'),
        dutyRoster('2026-12-07', 'E D'),
        timing: _known,
      );
      // Home at midnight, up again at 05:20.
      expect(spans(ribbon), contains('shortSleep 0:0-5:20'));
    });

    test('puts the sleep after the last night, not between two shifts', () {
      final ribbon = DutyRibbon.at(
        dutyTime('2026-12-11 23:30'),
        _roster,
        timing: _known,
      );
      expect(spans(ribbon), contains('drowsy 2:0-6:0'));
      expect(spans(ribbon), contains('sleep 8:0-14:0'));
    });
  });

  test('timing comes back from what was saved', () {
    const timing = DutyTiming(commuteMinutes: 25, prepareMinutes: 50);
    expect(
      DutyTiming.fromValue(const {'commuteMinutes': 25, 'prepareMinutes': 50}),
      timing,
    );
    expect(DutyTiming.fromValue(const {}).knowsCommute, isFalse);
  });
}
