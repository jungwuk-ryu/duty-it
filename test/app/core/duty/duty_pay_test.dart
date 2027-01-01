import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_pay.dart';
import 'package:duty_it/app/core/duty/duty_payslip.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

const _long = DutyType(
  id: 'l1',
  letter: 'D12',
  name: '12시간 데이',
  kind: DutyKind.day,
  startMinute: 7 * 60,
  endMinute: 19 * 60,
);
const _standby = DutyType(
  id: 'c1',
  letter: '콜',
  name: '콜 대기',
  kind: DutyKind.call,
  startMinute: 18 * 60,
  endMinute: 8 * 60,
);

void main() {
  const wage = DutyWage(hourlyWon: 10000);
  final december = dutyDate('2026-12-01');

  test('divides a monthly wage by the hours the law sets', () {
    expect(const DutyWage(monthlyWon: 3344000).perHour, 16000);
    expect(const DutyWage().perHour, isNull);
    // What the payslip says goes before what we work out.
    expect(
      const DutyWage(monthlyWon: 3344000, hourlyWon: 17000).perHour,
      17000,
    );
  });

  test('adds half for the hours of the night', () {
    // An evening has one hour past ten, a night seven before six.
    final pay = DutyExtraPay.of(dutyRoster('2026-12-01', 'D E N'), december);
    expect(pay.nightMinutes, 8 * 60);
    expect(pay.nights, 1);
    expect(pay.extraWon(wage), 8 * 5000);
  });

  test('adds half on a holiday, and all of it past eight hours', () {
    final pay = DutyExtraPay.of(
      dutyRoster('2026-12-25', 'l1', types: const [_long]),
      december,
    );
    expect(pay.holidayMinutes, 12 * 60);
    expect(pay.holidayMinutesPastEight, 4 * 60);
    expect(pay.extraWon(wage), 8 * 5000 + 4 * 10000);
  });

  test('pays a holiday to the shift that starts on it', () {
    // The night of the 24th runs into Christmas, the one of the 25th out of it.
    final eve = DutyExtraPay.of(dutyRoster('2026-12-24', 'N'), december);
    expect(eve.holidayMinutes, 0);
    final christmas = DutyExtraPay.of(dutyRoster('2026-12-25', 'N'), december);
    expect(christmas.holidayMinutes, 8 * 60);
    // A Saturday is no holiday.
    final saturday = DutyExtraPay.of(dutyRoster('2026-12-26', 'D'), december);
    expect(saturday.holidayMinutes, 0);
  });

  test('adds what the hospital pays on top', () {
    const extra = DutyWage(
      hourlyWon: 10000,
      nightAllowanceWon: 20000,
      standbyAllowanceWon: {'c1': 30000},
    );
    final pay = DutyExtraPay.of(
      dutyRoster(
        '2026-12-01',
        'N c1',
        types: const [_standby],
        written: const {
          // From 21:00 to 23:00, an hour of it at night.
          '2026-12-02': DutyDay(callOuts: [(start: 1260, end: 1380)]),
        },
      ),
      december,
      wage: extra,
    );
    expect(pay.standbyWon, 30000);
    expect(pay.calledOutMinutes, 120);
    expect(pay.standbyNightMinutes, 60);
    expect(pay.extraWon(extra), 35000 + 20000 + 30000 + 30000 + 5000);
  });

  test('says where it comes from, adding up to the same', () {
    const odd = DutyWage(hourlyWon: 15311, nightAllowanceWon: 7000);
    final pay = DutyExtraPay.of(
      dutyRoster('2026-12-24', 'N l1 E', types: const [_long]),
      december,
      wage: odd,
    );
    final lines = pay.lines(odd);
    expect(
      [for (final line in lines) line.label],
      ['야간 8시간 × 50%', '휴일 8시간 × 50%', '휴일 8시간 넘긴 4시간 × 100%', '나이트 수당 1번'],
    );
    expect(lines.map((line) => line.won), [61244, 61244, 61244, 7000]);
    expect(pay.extraWon(odd), 3 * 61244 + 7000);
    expect(pay.lines(const DutyWage()), isEmpty);
    // A month of days has nothing to add.
    final days = DutyExtraPay.of(dutyRoster('2026-12-01', 'D D'), december);
    expect(days.lines(odd), isEmpty);
    expect(days.extraWon(odd), 0);
  });

  test('keeps overtime apart: the hospital decides on it', () {
    final pay = DutyExtraPay.of(
      dutyRoster(
        '2026-12-01',
        'D',
        written: const {'2026-12-01': DutyDay(overtimeMinutes: 40)},
      ),
      december,
    );
    expect(pay.extraWon(wage), 0);
    expect(pay.overtimeWon(wage), 10000);
  });

  test('says nothing about money before the wage is known', () {
    final pay = DutyExtraPay.of(dutyRoster('2026-12-01', 'N'), december);
    expect(pay.extraWon(const DutyWage()), isNull);
    expect(pay.overtimeWon(const DutyWage()), isNull);
  });

  test('a wage comes back from what was saved as it was', () {
    const saved = DutyWage(
      monthlyWon: 3000000,
      nightAllowanceWon: 10000,
      standbyAllowanceWon: {'c1': 30000},
    );
    expect(DutyWage.fromValue(saved.toValue()), saved);
  });

  group('a payslip', () {
    final roster = dutyRoster(
      '2026-11-15',
      'N N E D V hf N',
      written: const {'2026-11-18': DutyDay(overtimeMinutes: 40)},
    );

    test('covers the calendar month', () {
      final slip = DutyPayslip.of(roster, dutyDate('2026-11-01'));
      expect(slip.from, dutyDate('2026-11-01'));
      expect(slip.to, dutyDate('2026-11-30'));
      expect(slip.values[PayslipItem.nights], 3);
      expect(slip.values[PayslipItem.nightHours], 3 * 7 + 1);
      expect(slip.values[PayslipItem.leaveDays], 1.5);
      expect(slip.values[PayslipItem.overtimeHours], closeTo(2 / 3, 1e-9));
      expect(slip.isComplete, isFalse);
      expect(slip.knownDays, 7);
    });

    test('or the days since the last pay period', () {
      final slip = DutyPayslip.of(roster, dutyDate('2026-12-01'), firstDay: 16);
      expect(slip.from, dutyDate('2026-11-16'));
      expect(slip.to, dutyDate('2026-12-15'));
      expect(slip.periodDays, 30);
      expect(slip.values[PayslipItem.nights], 2);
      expect(slip.days[PayslipItem.nights], [
        dutyDate('2026-11-16'),
        dutyDate('2026-11-21'),
      ]);
    });

    test('has the time worked from standby', () {
      final roster = dutyRoster(
        '2026-12-24',
        'c1 c1 c1',
        types: const [_standby],
        written: const {
          // From half past nine to ten past one, and from two to three.
          '2026-12-24': DutyDay(callOuts: [(start: 1290, end: 1510)]),
          '2026-12-25': DutyDay(callOuts: [(start: 1560, end: 1620)]),
        },
      );
      final slip = DutyPayslip.of(roster, december);
      expect(slip.values[PayslipItem.overtimeHours], closeTo(220 / 60, 1e-9));
      expect(slip.days[PayslipItem.overtimeHours], [dutyDate('2026-12-24')]);
      // On Christmas it is work on a holiday.
      expect(slip.values[PayslipItem.holidayHours], 1);
      expect(slip.days[PayslipItem.holidayHours], [dutyDate('2026-12-25')]);
      expect(slip.values[PayslipItem.nightHours], closeTo(250 / 60, 1e-9));
      expect(slip.values[PayslipItem.nights], 0);

      final pay = DutyExtraPay.of(roster, december);
      expect(pay.calledOutMinutes, 280);
      expect(pay.standbyNightMinutes, 250);
      expect(pay.standbyHolidayMinutes, 60);
    });

    test('is allowed to round', () {
      final slip = DutyPayslip.of(roster, dutyDate('2026-11-01'));
      expect(slip.differenceFrom(PayslipItem.overtimeHours, 0.7), 0);
      expect(slip.differenceFrom(PayslipItem.overtimeHours, 0.67), 0);
      expect(slip.differenceFrom(PayslipItem.nights, 2), -1);
      expect(
        slip.differenceFrom(PayslipItem.overtimeHours, 0),
        closeTo(-2 / 3, 1e-9),
      );
    });
  });
}
