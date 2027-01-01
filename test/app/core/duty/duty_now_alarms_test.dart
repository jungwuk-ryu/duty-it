import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/wake/wake_check.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// From Monday the 7th: two days, three nights, three days off, an evening,
/// a day off and two days.
final _roster = dutyRoster('2026-12-07', 'D D N N N O O O E O D D');
const _known = DutyTiming(commuteMinutes: 40);

DutyNow _at(
  String time, {
  DutyTiming timing = _known,
  WakeStanding? standing = WakeStanding.on,
  WakeTrouble? trouble,
  bool isSettled = true,
  WakeSettings settings = const WakeSettings(),
  Map<DateTime, WakeDay> days = const {},
}) {
  final now = dutyTime(time);
  final from = dutyDate(time.split(' ').first);
  return DutyNow.at(
    now,
    _roster,
    timing: timing,
    alarms: standing == null
        ? null
        : (
            plan: WakePlan.of(
              _roster,
              timing: timing,
              settings: settings,
              days: days,
              from: from.subtract(const Duration(days: 1)),
              to: from.add(const Duration(days: 60)),
            ),
            standing: standing,
            trouble: trouble,
            isSettled: isSettled,
          ),
  );
}

extension on DutyNow {
  List<String> get texts => [for (final hint in hints) hint.text];
  DutyHint get first => hints.first.hint;
}

void main() {
  test('says nothing of alarms where the phone has none of ours', () {
    final now = _at('2026-12-07 21:00', standing: null);
    expect(now.hasAlarms, isFalse);
    expect(now.texts.first, '05:20 기상');
    expect(now.first, DutyHint.wakeTime);
    expect(now.alarm, isNull);
  });

  group('for a day duty', () {
    const evening = '2026-12-07 21:00';

    test('tells of the alarm that is going to ring', () {
      final now = _at(evening);
      expect(now.hasAlarms, isTrue);
      expect(now.texts.first, '05:20 기상 알람');
      expect(now.first, DutyHint.alarm);
      expect(now.alarm, '2026-12-08:WAKE');
    });

    test('tells of one that is turned off, just once or for its kind', () {
      final once = _at(
        evening,
        days: {dutyDate('2026-12-08'): const WakeDay(skipsWake: true)},
      );
      expect(once.texts.first, '05:20 기상 · 알람 꺼짐');
      expect(once.first, DutyHint.alarmOff);
      expect(once.alarm, '2026-12-08:WAKE');
      final kind = _at(evening, settings: const WakeSettings(dayOn: false));
      expect(kind.first, DutyHint.alarmOff);
      expect(kind.alarm, '2026-12-08:WAKE');
    });

    test('offers one until somebody has said what they think of it', () {
      final offered = _at(
        evening,
        standing: WakeStanding.off,
        isSettled: false,
      );
      expect(offered.texts.first, '05:20 기상 · 알람 맞추기');
      expect(offered.first, DutyHint.setAlarm);
      expect(offered.alarm, '2026-12-08:WAKE');
      final waved = _at(evening, standing: WakeStanding.off);
      expect(waved.texts.first, '05:20 기상');
      expect(waved.first, DutyHint.wakeTime);
    });

    test('has the time alone where the phone cannot ring', () {
      final now = _at(evening, standing: WakeStanding.timesOnly);
      expect(now.texts.first, '05:20 기상');
      expect(now.first, DutyHint.wakeTime);
      expect(now.hasAlarms, isTrue);
    });

    test('asks for the way to work before anything else', () {
      const unknown = DutyTiming();
      expect(_at(evening, timing: unknown).texts, ['출발 시각 맞추기']);
      final offered = _at(
        evening,
        timing: unknown,
        standing: WakeStanding.off,
        isSettled: false,
      );
      expect(offered.texts, ['출근 알람 맞추기']);
      expect(offered.first, DutyHint.setAlarm);
      expect(_at(evening, timing: unknown, standing: WakeStanding.off).texts, [
        '출발 시각 맞추기',
      ]);
    });

    test('is over once it has rung', () {
      expect(_at('2026-12-08 05:40').hints.map((line) => line.hint), [
        DutyHint.leaveTime,
      ]);
    });
  });

  group('trouble', () {
    test('comes first of all, and leaves the time where it was', () {
      final now = _at(
        '2026-12-07 21:00',
        standing: WakeStanding.refused,
        trouble: WakeTrouble.silent,
      );
      expect(now.texts.take(2), ['알람 권한이 꺼졌어요', '05:20 기상']);
      expect(now.first, DutyHint.alarmTrouble);
      expect(now.trouble, WakeTrouble.silent);
      // Also during a duty, long before the next alarm.
      final working = _at(
        '2026-12-08 09:00',
        standing: WakeStanding.refused,
        trouble: WakeTrouble.late,
      );
      expect(working.texts.first, '알람이 늦을 수 있어요');
    });

    test('is none where nothing is to ring any more', () {
      final now = _at(
        '2026-12-18 09:00',
        standing: WakeStanding.refused,
        trouble: WakeTrouble.silent,
      );
      expect(now.trouble, isNull);
      expect(now.first, isNot(DutyHint.alarmTrouble));
    });
  });

  group('for a night', () {
    test('tells when the nap before it ends', () {
      final before = _at('2026-12-09 12:00');
      expect(before.texts.first, '18:00 낮잠 · 19:30 알람');
      expect(before.first, DutyHint.alarm);
      expect(before.alarm, '2026-12-09:NAP');
      final during = _at('2026-12-09 18:40');
      expect(during.texts.first, '19:30 낮잠 기상 알람');
      expect(during.alarm, '2026-12-09:NAP');
      expect(
        _at('2026-12-09 19:40').hints.map((line) => line.hint),
        isNot(contains(DutyHint.alarm)),
      );
    });

    test('says so when the nap has no alarm, but not in the middle of it', () {
      const none = WakeSettings(nightOn: false);
      expect(
        _at('2026-12-09 12:00', settings: none).texts.first,
        '18:00 낮잠 · 알람 꺼짐',
      );
      expect(
        _at('2026-12-09 18:40', settings: none).hints.map((line) => line.hint),
        isNot(contains(DutyHint.alarmOff)),
      );
      final plain = _at('2026-12-09 12:00', standing: WakeStanding.off);
      expect(plain.texts.first, '18:00 낮잠 90분');
    });

    test('goes on to the sleep after it', () {
      // Right after the duty there is something to write down first.
      final ended = _at('2026-12-10 07:20');
      expect(ended.first, DutyHint.logLeaving);
      expect(ended.texts.last, '14:00 기상 알람');
      expect(ended.alarm, '2026-12-09:AFTER_NIGHT');
      final asleep = _at('2026-12-10 10:00');
      expect(asleep.texts.first, '14:00 기상 알람');
      expect(asleep.first, DutyHint.alarm);
      // The card tells of the time by itself.
      expect(
        _at('2026-12-10 10:00', standing: WakeStanding.off).texts,
        isNot(contains(startsWith('14:00 기상'))),
      );
      expect(
        _at('2026-12-10 10:00', standing: WakeStanding.timesOnly).texts,
        isNot(contains(startsWith('14:00 기상'))),
      );
    });
  });

  group('for an evening', () {
    test('has people sleep in the night before', () {
      final now = _at('2026-12-14 23:30');
      expect(now.texts.first, '알람 없이 푹 자도 돼요');
      expect(now.first, DutyHint.noAlarm);
      expect(now.alarm, '2026-12-15:WAKE');
      // In the morning they are up already.
      expect(_at('2026-12-15 09:00').first, DutyHint.leaveTime);
      // Whoever has no alarms does not wonder about one.
      expect(
        _at('2026-12-14 23:30', standing: WakeStanding.off).first,
        DutyHint.leaveTime,
      );
    });

    test('tells of the alarm of those who want one', () {
      const on = WakeSettings(eveningOn: true);
      final now = _at('2026-12-14 23:30', settings: on);
      expect(now.texts.first, '10:00 기상 알람');
      expect(now.first, DutyHint.alarm);
      expect(_at('2026-12-15 11:00', settings: on).first, DutyHint.leaveTime);
    });
  });
}
