import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/wake/hard_morning.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

const _timing = DutyTiming(commuteMinutes: 40);
const _all = [
  WakeMission.scan,
  WakeMission.duty,
  WakeMission.light,
  WakeMission.walk,
  WakeMission.drip,
];

WakePlan _plan(
  String ids, {
  String first = '2026-12-07',
  DutyTiming timing = _timing,
  WakeSettings settings = const WakeSettings(),
  Map<String, WakeDay> days = const {},
  List<WakeMission> missions = _all,
  List<DutyType> types = const [],
}) => WakePlan.of(
  dutyRoster(first, ids, types: types),
  timing: timing,
  settings: settings,
  from: dutyDate(first),
  to: DutyRoster.dayAfter(dutyDate(first), 62),
  days: {
    for (final MapEntry(:key, :value) in days.entries) dutyDate(key): value,
  },
  missions: missions,
);

extension on WakePlan {
  /// `12-07 05:20 데이 기상`.
  List<String> get said => [
    for (final alarm in alarms)
      '${alarm.ringsAt.toIso8601String().substring(5, 16).replaceFirst('T', ' ')}'
          ' ${alarm.label}',
  ];
}

void main() {
  test('counts back from the start by day', () {
    expect(_plan('D T O').said, ['12-07 05:20 데이 기상', '12-08 07:20 교육 기상']);
    final alarm = _plan('D').alarms.single;
    expect(alarm.key, '2026-12-07:WAKE');
    expect(alarm.leavesAt, dutyTime('2026-12-07 06:20'));
    expect(
      _plan(
        'D T',
        timing: const DutyTiming(
          commuteMinutes: 25,
          prepareMinutes: 50,
          earlyMinutes: 10,
          dayAdjustMinutes: 20,
          educationAdjustMinutes: -30,
        ),
      ).said,
      ['12-07 05:55 데이 기상', '12-08 07:05 교육 기상'],
    );
  });

  test('has the phone looked over before they go to sleep', () {
    Map<String, DateTime> checks(String ids) => {
      for (final alarm in _plan(ids).alarms) alarm.key: alarm.checksAt,
    };
    expect(checks('O D D'), {
      '2026-12-08:WAKE': dutyTime('2026-12-07 21:00'),
      '2026-12-09:WAKE': dutyTime('2026-12-08 21:00'),
    });
    // Off work at eleven, they look at the phone then.
    expect(checks('E D'), {'2026-12-08:WAKE': dutyTime('2026-12-07 23:00')});
    expect(checks('N N O'), {
      '2026-12-07:NAP': dutyTime('2026-12-07 17:30'),
      '2026-12-07:AFTER_NIGHT': dutyTime('2026-12-08 07:00'),
      '2026-12-08:AFTER_NIGHT': dutyTime('2026-12-09 07:00'),
    });
    // A long way to work makes for a short night.
    final far = _plan('D', timing: const DutyTiming(commuteMinutes: 120));
    expect(far.alarms.single.ringsAt, dutyTime('2026-12-07 04:00'));
    expect(far.alarms.single.checksAt, dutyTime('2026-12-06 20:00'));
  });

  test('never lets one sleep past the time to leave', () {
    const timing = DutyTiming(
      commuteMinutes: 40,
      prepareMinutes: 20,
      dayAdjustMinutes: 60,
    );
    final alarm = _plan('D', timing: timing).alarms.single;
    expect(alarm.ringsAt, dutyTime('2026-12-07 06:20'));
    expect(alarm.ringsAt, alarm.leavesAt);
  });

  test('rings for the nap before the first night and after each', () {
    expect(_plan('N N O').said, [
      '12-07 19:30 낮잠 기상',
      '12-08 14:00 나이트 뒤 기상',
      '12-09 14:00 나이트 뒤 기상',
    ]);
    expect(
      _plan(
        'N',
        timing: const DutyTiming(
          commuteMinutes: 40,
          nightAdjustMinutes: -20,
          afterNightMinutes: 480,
        ),
      ).said,
      ['12-07 19:10 낮잠 기상', '12-08 15:00 나이트 뒤 기상'],
    );
    // The night before the days asked for makes this one the second.
    final roster = dutyRoster('2026-12-07', 'N N');
    final second = WakePlan.of(
      roster,
      timing: _timing,
      settings: const WakeSettings(),
      from: dutyDate('2026-12-08'),
      to: dutyDate('2026-12-20'),
    );
    expect(second.said, ['12-09 14:00 나이트 뒤 기상']);
  });

  test('keeps one time for every evening, where it is wanted at all', () {
    expect(_plan('E').said, isEmpty);
    expect(_plan('E', settings: const WakeSettings(eveningOn: true)).said, [
      '12-07 10:00 이브닝 기상',
    ]);
    // Late enough only as long as there is time to get ready.
    expect(
      _plan(
        'E',
        settings: const WakeSettings(eveningOn: true, eveningWakeMinute: 840),
      ).said,
      ['12-07 13:20 이브닝 기상'],
    );
  });

  test('gets one up once where a shift follows a night', () {
    const evenings = WakeSettings(eveningOn: true);
    // Ten in the morning is no time to wake somebody who came home at eight.
    expect(_plan('N E', settings: evenings).said, [
      '12-07 19:30 낮잠 기상',
      '12-08 13:20 나이트 뒤 기상',
    ]);
    expect(
      _plan(
        'N E',
        settings: const WakeSettings(eveningOn: true, nightOn: false),
      ).said,
      ['12-08 10:00 이브닝 기상'],
    );
    const lecture = DutyType(
      id: 'pm',
      letter: '교',
      name: '오후 교육',
      kind: DutyKind.education,
      startMinute: 14 * 60,
      endMinute: 16 * 60,
    );
    expect(_plan('N pm', types: [lecture]).said, [
      '12-07 19:30 낮잠 기상',
      '12-08 12:20 오후 교육 기상',
    ]);
    // Where the lecture has no alarm of its own the one after the night does.
    expect(
      _plan(
        'N pm',
        types: [lecture],
        settings: const WakeSettings(educationOn: false),
      ).said,
      ['12-07 19:30 낮잠 기상', '12-08 12:20 나이트 뒤 기상'],
    );
    // Straight on into the day there is no sleep to be woken from.
    expect(_plan('N D').said, ['12-07 19:30 낮잠 기상']);
    // Either of the two without the other.
    expect(_plan('N N', settings: const WakeSettings(napOn: false)).said, [
      '12-08 14:00 나이트 뒤 기상',
      '12-09 14:00 나이트 뒤 기상',
    ]);
    expect(
      _plan('N N', settings: const WakeSettings(afterNightOn: false)).said,
      ['12-07 19:30 낮잠 기상'],
    );
  });

  test('goes by the kind of a duty of one\'s own', () {
    const middle = DutyType(
      id: 'M',
      letter: 'M',
      name: '중간 근무',
      kind: DutyKind.day,
      startMinute: 10 * 60,
      endMinute: 18 * 60,
    );
    const call = DutyType(
      id: 'C',
      letter: 'C',
      name: '콜 대기',
      kind: DutyKind.call,
      startMinute: 8 * 60,
      endMinute: 20 * 60,
    );
    expect(_plan('M C V O -', types: [middle, call]).said, [
      '12-07 08:20 중간 근무 기상',
    ]);
    expect(
      _plan(
        'M',
        types: [middle],
        settings: const WakeSettings(dayOn: false),
      ).said,
      isEmpty,
    );
  });

  test('says nothing about a time to leave nobody told it', () {
    expect(_plan('D N O', timing: const DutyTiming()).said, [
      '12-09 14:00 나이트 뒤 기상',
    ]);
  });

  test('keeps an alarm turned off this once in sight, but does not ring', () {
    final plan = _plan(
      'D D N',
      days: const {
        '2026-12-08': WakeDay(skipsWake: true),
        '2026-12-09': WakeDay(skipsNap: true),
      },
    );
    expect(plan.alarms.map((alarm) => alarm.isSkipped), [
      false,
      true,
      true,
      false,
    ]);
    expect(plan.after(dutyTime('2026-12-07 05:19'))!.key, '2026-12-07:WAKE');
    // An alarm is over at the minute it rings.
    expect(
      plan.after(dutyTime('2026-12-07 05:20'))!.key,
      '2026-12-09:AFTER_NIGHT',
    );
    expect(plan.after(dutyTime('2026-12-10 14:00')), isNull);
    expect(plan.on(dutyDate('2026-12-09')).map((alarm) => alarm.label), [
      '낮잠 기상',
      '나이트 뒤 기상',
    ]);
  });

  group('a morning easily slept through', () {
    HardMorning? hard(String ids, {List<DutyType> types = const []}) =>
        _plan(ids, types: types).alarms.last.hard;

    test('comes after a short rest', () {
      final morning = hard('E D')!;
      expect(morning.reason, HardMorningReason.shortRest);
      expect(morning.words, '앞 근무가 끝나고 8시간 뒤 출근');
      expect(morning.sentence, '퇴근 8시간 만의 출근, 단단히 깨우는 날');
      expect(hard('D D'), isNull);
    });

    test('comes after nights, until they are slept off', () {
      final morning = hard('N N O D')!;
      expect(morning.words, '나이트 뒤 첫 데이');
      expect(morning.sentence, '나이트 뒤 첫 데이, 단단히 깨우는 날');
      expect(hard('N O O O O D')!.reason, HardMorningReason.afterNights);
      expect(hard('N O O O O O T')!.words, '5일 쉬고 첫 교육');
      expect(hard('N O D D'), isNull);
    });

    test('comes after days off', () {
      final morning = hard('D O O T')!;
      expect(morning.reason, HardMorningReason.afterDaysOff);
      expect(morning.words, '2일 쉬고 첫 교육');
      expect(morning.sentence, '2일 쉬고 첫 교육, 단단히 깨우는 날');
      expect(hard('D O D'), isNull);
      // Nobody knows what was before the first duty written down.
      expect(hard('O O D'), isNull);
    });

    test('is only one that starts early', () {
      const late = DutyType(
        id: 'M',
        letter: 'M',
        name: '중간 근무',
        kind: DutyKind.day,
        startMinute: 10 * 60,
        endMinute: 18 * 60,
      );
      expect(hard('D O O M', types: const [late]), isNull);
      final evening = _plan(
        'D O O E',
        settings: const WakeSettings(eveningOn: true),
      ).alarms.last;
      expect(evening.hard, isNull);
    });
  });

  group('a mission', () {
    test('is for the hard mornings, for all early ones or for none', () {
      List<WakeMission?> missions(MissionDays days) => [
        for (final alarm in _plan(
          'D D O O D N',
          settings: WakeSettings(missionDays: days, mission: WakeMission.drip),
        ).alarms)
          alarm.mission,
      ];
      const drip = WakeMission.drip;
      expect(missions(MissionDays.hard), [null, null, drip, null, null]);
      expect(missions(MissionDays.early), [drip, drip, drip, null, null]);
      expect(missions(MissionDays.never), [null, null, null, null, null]);
    });

    test('is for the days picked by hand, whatever the rule', () {
      List<bool> missions(MissionDays days) => [
        for (final alarm in _plan(
          'D D O O D',
          settings: WakeSettings(missionDays: days),
          days: const {
            '2026-12-07': WakeDay(usesMission: true),
            '2026-12-11': WakeDay(usesMission: false),
          },
        ).alarms)
          alarm.mission != null,
      ];
      expect(missions(MissionDays.hard), [true, false, false]);
      expect(missions(MissionDays.early), [true, true, false]);
      expect(missions(MissionDays.never), [true, false, false]);
    });

    test('is one the phone is able to give', () {
      WakeMission? given(WakeMission mission, List<WakeMission> missions) =>
          _plan(
            'E D',
            settings: WakeSettings(mission: mission),
            missions: missions,
          ).alarms.last.mission;
      expect(given(WakeMission.scan, _all), WakeMission.scan);
      expect(
        given(WakeMission.scan, const [WakeMission.duty, WakeMission.drip]),
        WakeMission.duty,
      );
      expect(given(WakeMission.scan, const []), isNull);
    });

    test('is another one each day when it is to change', () {
      final alarms = _plan(
        'D D D D D',
        settings: const WakeSettings(
          missionDays: MissionDays.early,
          mission: WakeMission.mix,
        ),
      ).alarms;
      final given = [for (final alarm in alarms) alarm.mission];
      expect(given.toSet(), hasLength(5));
      expect(given, isNot(contains(WakeMission.mix)));
    });
  });
}
