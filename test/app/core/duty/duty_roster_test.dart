import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

const _callOutsOnly = DutyType(
  id: 'c1',
  letter: '콜',
  name: '콜 대기',
  kind: DutyKind.call,
  startMinute: 18 * 60,
  endMinute: 8 * 60,
);
const _wholeStandby = DutyType(
  id: 'c2',
  letter: '당',
  name: '당직',
  kind: DutyKind.call,
  startMinute: 18 * 60,
  endMinute: 8 * 60,
  countsWholeStandby: true,
);

void main() {
  test('a day without a duty is unknown, not a day off', () {
    final roster = dutyRoster('2026-12-01', 'N - O');
    expect(roster.typeOn(dutyDate('2026-12-02')), isNull);
    expect(roster.isOff(dutyDate('2026-12-02')), isFalse);
    // The night was two days before, not the day before.
    expect(roster.isRecovery(dutyDate('2026-12-03')), isFalse);
  });

  test('a letter nobody explained stands for no duty at all', () {
    final roster = dutyRoster('2026-12-01', 'zz9 D');
    final type = roster.typeOn(dutyDate('2026-12-01'))!;
    expect(type.kind, DutyKind.unknown);
    expect(type.letter, '?');
    expect(roster.shifts, hasLength(1));
    expect(roster.usable.any((type) => type.id == 'zz9'), isFalse);
  });

  test('nights run over the end of a month and a year', () {
    final roster = dutyRoster('2026-12-30', 'N N N O');
    expect(roster.nightRun(dutyDate('2026-12-30')), (index: 1, length: 3));
    expect(roster.nightRun(dutyDate('2027-01-01')), (index: 3, length: 3));
    expect(roster.nightRun(dutyDate('2027-01-02')), (index: 0, length: 0));
    expect(roster.isRecovery(dutyDate('2027-01-02')), isTrue);
    expect(
      roster.shiftOn(dutyDate('2026-12-31'))!.end,
      dutyTime('2027-01-01 07:00'),
    );
  });

  test('knows which duties of a kind are usual of late', () {
    const early = DutyType(
      id: 'early',
      letter: 'd',
      name: '이른 데이',
      kind: DutyKind.day,
      startMinute: 6 * 60,
      endMinute: 14 * 60,
    );
    const types = [early];
    List<String> usual(String ids) => [
      for (final type in dutyRoster(
        '2026-12-01',
        ids,
        types: types,
      ).usualOf(DutyKind.day))
        type.id,
    ];
    expect(usual('D early D O E'), ['D', 'early']);
    expect(usual('D early early O E'), ['early', 'D']);
    // Nobody is left without one to set an alarm for.
    expect(usual('E N O'), ['D']);
    // What was usual half a year ago is not any more.
    expect(usual('${'D ' * 90}${'early ' * 60}'), ['early']);
  });

  group('rest', () {
    test('of eight hours from an evening to a day is too short', () {
      final roster = dutyRoster('2026-12-07', 'E D');
      final gap = roster.shortRests[dutyDate('2026-12-08')]!;
      expect(gap.reason, ShortRest.underElevenHours);
      expect(gap.rest, const Duration(hours: 8));
      expect(gap.nights, 0);
    });

    test('of sixteen hours between two days is fine', () {
      expect(dutyRoster('2026-12-07', 'D D E').shortRests, isEmpty);
    });

    test('after two nights should be two days', () {
      // Off the night on the 3rd at 07:00, back on the 4th at 07:00.
      final short = dutyRoster('2026-12-01', 'N N O D');
      final gap = short.shortRests[dutyDate('2026-12-04')]!;
      expect(gap.reason, ShortRest.afterNights);
      expect(gap.rest, const Duration(hours: 24));
      expect(gap.nights, 2);

      expect(dutyRoster('2026-12-01', 'N N O O D').shortRests, isEmpty);
      // One night alone needs no more than any other shift.
      expect(dutyRoster('2026-12-01', 'N O D').shortRests, isEmpty);
    });

    test('is none when a shift runs into the next', () {
      final gap = dutyRoster('2026-12-01', 'N D').shortRests.values.single;
      expect(gap.rest, Duration.zero);
    });

    test('can only be shorter with a day nobody entered in between', () {
      final gap = dutyRoster('2026-12-01', 'N N - D').shortRests.values.single;
      expect(gap.reason, ShortRest.afterNights);
      expect(gap.rest, const Duration(hours: 24));
    });
  });

  group('standby', () {
    test('counts only the time called in', () {
      final roster = dutyRoster(
        '2026-12-01',
        'c1 D',
        types: const [_callOutsOnly],
        written: const {
          '2026-12-01': DutyDay(callOuts: [(start: 1470, end: 1560)]),
        },
      );
      // Called in from 00:30 to 02:00, then a day shift at seven.
      expect(roster.work, hasLength(2));
      expect(roster.work.first.calledOut, isTrue);
      expect(roster.work.first.start, dutyTime('2026-12-02 00:30'));
      final gap = roster.shortRests[dutyDate('2026-12-02')]!;
      expect(gap.rest, const Duration(hours: 5));
      expect(roster.shifts, hasLength(1));
    });

    test('without a call leaves the rest whole', () {
      final roster = dutyRoster(
        '2026-12-01',
        'c1 D',
        types: const [_callOutsOnly],
      );
      expect(roster.shortRests, isEmpty);
    });

    test('counts wholly where the hospital says so', () {
      final roster = dutyRoster(
        '2026-12-01',
        'c2 E',
        types: const [_wholeStandby],
      );
      expect(roster.work.first.standby, isTrue);
      expect(roster.shortRests.values.single.rest, const Duration(hours: 7));
      expect(
        roster.workBefore(dutyDate('2026-12-02'))!.day,
        dutyDate('2026-12-01'),
      );
    });
  });

  test('knows what is going on at a moment', () {
    final roster = dutyRoster('2026-12-07', 'D N');
    final during = dutyTime('2026-12-08 23:30');
    expect(roster.shiftAt(during)!.isNight, isTrue);
    expect(roster.shiftBefore(during)!.day, dutyDate('2026-12-07'));
    expect(roster.shiftAfter(during), isNull);
    // It is over the minute it ends, and has begun the minute it starts.
    expect(roster.shiftAt(dutyTime('2026-12-07 15:00')), isNull);
    expect(roster.shiftAt(dutyTime('2026-12-07 07:00')), isNotNull);
  });

  test('keeps an archived duty out of lists but on its days', () {
    const old = DutyType(
      id: 'o1',
      letter: 'M',
      name: '중간 근무',
      kind: DutyKind.day,
      startMinute: 660,
      endMinute: 1140,
      archived: true,
    );
    final roster = dutyRoster('2026-12-01', 'o1', types: const [old]);
    expect(roster.typeOn(dutyDate('2026-12-01')), old);
    expect(roster.usable.contains(old), isFalse);
    expect(roster.countOf('o1'), 1);
  });
}
