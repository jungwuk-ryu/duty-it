import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_year_summary.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// December 2026 starts on a Tuesday and has Christmas on a Friday.
const _december =
    'D D E E N '
    'N O O D D E E '
    'O O D D N N N '
    'O O V D E E O '
    'O D D hf O';

const _standby = DutyType(
  id: 'c1',
  letter: '콜',
  name: '콜 대기',
  kind: DutyKind.call,
  startMinute: 18 * 60,
  endMinute: 8 * 60,
);

DutyMonthSummary _summary(DutyRoster roster, String month, {int? offDays}) =>
    DutyMonthSummary.of(roster, dutyDate('$month-01'), monthlyOffDays: offDays);

void main() {
  test('counts of standby what the hospital counts as work', () {
    final month = _summary(
      dutyRoster(
        '2026-12-01',
        'D c1 c1 O',
        types: const [_standby],
        // From half past nine to ten past one.
        written: const {
          '2026-12-02': DutyDay(callOuts: [(start: 1290, end: 1510)]),
        },
      ),
      '2026-12',
    );
    expect(month.workMinutes, 8 * 60 + 220);
    expect(month.standbyMinutesOf(_standby), 220);
    // It is no shift for all that.
    expect(month.workDays, 1);
    expect(month.countOf(_standby), 2);

    final whole = DutyType.fromValue('c1', {
      ..._standby.toValue(),
      'countsWholeStandby': true,
    });
    final all = _summary(
      dutyRoster('2026-12-01', 'D c1 c1 O', types: [whole]),
      '2026-12',
    );
    expect(all.workMinutes, (8 + 2 * 14) * 60);
    expect(all.standbyMinutesOf(whole), 2 * 14 * 60);
  });

  test('adds up a month', () {
    final month = _summary(dutyRoster('2026-12-01', _december), '2026-12');
    expect(month.days, 31);
    expect(month.knownDays, 31);
    expect(month.isComplete, isTrue);
    expect(month.countOfKind(DutyKind.day), 9);
    expect(month.countOfKind(DutyKind.evening), 6);
    expect(month.countOfKind(DutyKind.night), 5);
    expect(month.workDays, 20);
    expect(month.workMinutes, 20 * 8 * 60);
    expect(month.offDays, 9);
    expect(month.leaveDays, 2);
    expect(month.restDays, 11);
    // A whole day of leave and half a one.
    expect(month.leaveQuarters, 6);
    // The 7th and the 20th.
    expect(month.recoveryDays, 2);
    expect(month.longestNightRun, 3);
    // Eight weekend days and Christmas.
    expect(month.redDays, 9);
    expect(month.offQuota, 9);
    expect(month.offBalance, 0);
    // The 5th, 6th, 12th and 19th, and Christmas.
    expect(month.workedRedDays, 5);
    expect(month.holidays, [dutyDate('2026-12-25')]);
    // The 26th and 27th.
    expect(month.weekends, 4);
    expect(month.freeWeekends, 1);
    expect([for (final run in month.restRuns) run.length], [2, 2, 3, 2, 2]);
    expect(month.longestRest!.first, dutyDate('2026-12-20'));
    expect(month.singleRests, 0);
  });

  test('takes the number of days off the hospital gives', () {
    final roster = dutyRoster('2026-12-01', _december);
    final month = _summary(roster, '2026-12', offDays: 10);
    expect(month.offQuota, 10);
    expect(month.offBalance, -1);
  });

  test('says nothing of a quota when the holidays are not known', () {
    final roster = dutyRoster('2031-01-01', 'O O D D D');
    expect(_summary(roster, '2031-01').offQuota, isNull);
    expect(_summary(roster, '2031-01').offBalance, isNull);
    expect(_summary(roster, '2031-01', offDays: 9).offBalance, -7);
  });

  test('leaves days nobody entered out of every count', () {
    // A Saturday off with nothing for the Sunday, a single day off at the
    // edge of what is known, and one between two shifts.
    final month = _summary(
      dutyRoster('2026-12-05', 'O - D O - D O D'),
      '2026-12',
    );
    expect(month.knownDays, 6);
    expect(month.isStarted, isTrue);
    expect(month.isComplete, isFalse);
    expect(month.weekends, 0);
    expect(month.singleRests, 1);
    expect(month.restByWeekday, [0, 0, 1, 0, 0, 1, 1]);
    expect(month.knownByWeekday, [0, 1, 1, 0, 1, 1, 2]);
  });

  test('counts a run of nights that began the month before whole', () {
    final roster = dutyRoster('2026-11-29', 'N N N O');
    expect(_summary(roster, '2026-12').longestNightRun, 3);
    expect(_summary(roster, '2026-12').countOfKind(DutyKind.night), 1);
    expect(_summary(roster, '2026-12').recoveryDays, 1);
  });

  test('takes overtime and meals from shifts only', () {
    final month = _summary(
      dutyRoster(
        '2026-12-01',
        'D O E D',
        written: const {
          '2026-12-01': DutyDay(overtimeMinutes: 40, mealSkipped: true),
          // Left over from a shift that became a day off.
          '2026-12-02': DutyDay(overtimeMinutes: 60, mealSkipped: true),
          '2026-12-03': DutyDay(overtimeMinutes: 0),
          '2026-12-04': DutyDay(overtimeMinutes: 25),
        },
      ),
      '2026-12',
    );
    expect(month.overtimeMinutes, 65);
    expect(month.overtimeDays, 2);
    expect(month.skippedMeals, 1);
  });

  group('compared with', () {
    test('the full months of the year before', () {
      final september = List.filled(30, 'D')..fillRange(0, 6, 'N');
      final october = List.filled(31, 'D')..fillRange(0, 8, 'N');
      final november = List.filled(20, 'N');
      final roster = dutyRoster(
        '2026-09-01',
        [...september, ...october, ...november].join(' '),
      );
      final usual = DutyMonthReference.average(roster, dutyDate('2026-12-01'));
      // November is missing its last days.
      expect(usual!.months, 2);
      expect(usual.shifts(DutyKind.night), 7);
      expect(usual.restDays, 0);
      // Before there were two full months to go by.
      expect(
        DutyMonthReference.average(roster, dutyDate('2026-10-01')),
        isNull,
      );
    });

    test('the month before', () {
      final roster = dutyRoster('2026-11-01', 'N N O O D');
      final before = DutyMonthReference.previous(
        roster,
        dutyDate('2026-12-01'),
      )!;
      expect(before.previousMonth, dutyDate('2026-11-01'));
      expect(before.shifts(DutyKind.night), 2);
      expect(before.restDays, 2);
      expect(
        DutyMonthReference.previous(roster, dutyDate('2027-01-01')),
        isNull,
      );
    });
  });

  group('a year', () {
    test('adds up the months with something in them', () {
      final roster = dutyRoster('2026-12-01', _december);
      final year = DutyYearSummary.of(roster, 2026);
      expect(year.filled, hasLength(1));
      expect(year.months, hasLength(12));
      expect(year.knownDays, 31);
      expect(year.offBalance, 0);
      expect(year.longestRest, (
        from: dutyDate('2026-12-20'),
        to: dutyDate('2026-12-22'),
        days: 3,
      ));
      expect(year.longestWork, (
        from: dutyDate('2026-12-01'),
        to: dutyDate('2026-12-06'),
        days: 6,
      ));
      expect(year.longestOvertime, isNull);
      expect(DutyYearSummary.of(roster, 2025).isEmpty, isTrue);
    });

    test('holds only whole months against what there should be', () {
      // December has all its days off, November only the first of its days.
      final roster = DutyRoster(
        types: const {},
        days: {
          ...dutyRoster('2026-11-01', 'D D D O').days,
          ...dutyRoster('2026-12-01', _december).days,
        },
      );
      final year = DutyYearSummary.of(roster, 2026);
      expect(year.filled, hasLength(2));
      expect([for (final month in year.complete) month.month.month], [12]);
      expect(year.offQuota, 9);
      expect(year.offBalance, 0);
      final given = DutyYearSummary.of(roster, 2026, monthlyOffDays: 8);
      expect(given.offQuota, 8);
      expect(given.offBalance, 1);
    });

    test('names every month that shares the top', () {
      final roster = dutyRoster(
        '2026-10-01',
        [
          ...['N', 'N', 'D', ...List.filled(28, 'D')],
          ...['N', 'D', 'D', ...List.filled(27, 'D')],
          ...['N', 'N', 'D'],
        ].join(' '),
      );
      final year = DutyYearSummary.of(roster, 2026);
      final top = year.top((month) => month.countOfKind(DutyKind.night));
      expect([for (final month in top) month.month.month], [10, 12]);
    });

    test('puts holidays together with the days around them', () {
      final roster = dutyRoster('2027-02-01', List.filled(29, 'D').join(' '));
      final groups = DutyYearSummary.of(roster, 2027).holidayGroups(roster);
      expect([for (final group in groups) group.name], ['설날', '삼일절']);
      expect(groups.first.days, [
        for (final day in [6, 7, 8, 9]) DateTime.utc(2027, 2, day),
      ]);
    });
  });
}
