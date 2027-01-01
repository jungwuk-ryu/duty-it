import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_payslip.dart';
import 'package:duty_it/app/core/duty/duty_payslip_check.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  final roster = dutyRoster(
    '2026-11-28',
    'N N O O N N N O D hf',
    written: const {'2026-12-06': DutyDay(overtimeMinutes: 90)},
  );
  final december = dutyDate('2026-12-01');
  final month = DutyPayslip.of(roster, december);
  final period = DutyPayslip.of(roster, december, firstDay: 16);

  DutyPayslipCheck check(Map<PayslipItem, String> typed, {DutyPayslip? slip}) =>
      DutyPayslipCheck(slip ?? month, december, {
        for (final MapEntry(key: item, value: text) in typed.entries)
          item.name: text,
      });

  test('finds what the slip has less or more of', () {
    final found = check({
      PayslipItem.nights: '2',
      PayslipItem.overtimeHours: '1.5',
      PayslipItem.leaveDays: '1',
    });
    expect(found.difference(PayslipItem.nights), -1);
    expect(found.difference(PayslipItem.overtimeHours), 0);
    expect(found.difference(PayslipItem.leaveDays), .5);
    // Nothing typed is no difference.
    expect(found.difference(PayslipItem.nightHours), isNull);
    expect(found.isEmpty(PayslipItem.nightHours), isTrue);
    expect(found.different, [PayslipItem.nights, PayslipItem.leaveDays]);
  });

  test('reads a comma as a point, and nothing it cannot read', () {
    double? read(String text) =>
        check({PayslipItem.nightHours: text}).onSlip(PayslipItem.nightHours);
    expect(read('22,5'), 22.5);
    expect(read(' 22. '), 22);
    expect(read('0'), 0);
    expect(read('많음'), isNull);
    expect(read('-3'), isNull);
    expect(read('12345'), isNull);
    expect(
      check({PayslipItem.nightHours: '많음'}).isEmpty(PayslipItem.nightHours),
      isFalse,
    );
  });

  test('names the days, with the month where there are two', () {
    expect(check({}).daysOf(PayslipItem.nights), '2–4일');
    expect(check({}).daysOf(PayslipItem.holidayHours), '');
    expect(
      check({}, slip: period).daysOf(PayslipItem.nights),
      '11월 28–29일, 12월 2–4일',
    );
  });

  test('puts it into a question for those who do the pay', () {
    expect(
      check({PayslipItem.nights: '2', PayslipItem.holidayHours: '8'}).question,
      '12월 급여(12월 1–31일 근무분) 확인 부탁드립니다.\n'
      '· 나이트: 제 기록 3번 (2–4일), 명세서 2번\n'
      '· 휴일 근무: 제 기록 0시간, 명세서 8시간',
    );
  });

  test('writes numbers as short as they are', () {
    expect(DutyPayslipCheck.number(6), '6');
    expect(DutyPayslipCheck.number(48.5), '48.5');
    expect(DutyPayslipCheck.number(100), '100');
    expect(DutyPayslipCheck.number(2 / 3), '0.67');
  });
}
