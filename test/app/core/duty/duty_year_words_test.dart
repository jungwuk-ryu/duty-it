import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_year_summary.dart';
import 'package:duty_it/app/core/duty/duty_year_words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  test('names the months that share the top', () {
    List<DutyMonthSummary> months(List<int> numbers) => [
      for (final month in numbers)
        DutyMonthSummary.of(
          dutyRoster('2026-01-01', ''),
          DateTime.utc(2026, month),
        ),
    ];
    expect(DutyYearWords.months(months([])), '');
    expect(DutyYearWords.months(months([3])), '3월');
    expect(DutyYearWords.months(months([3, 7])), '3월과 7월');
    expect(DutyYearWords.months(months([3, 7, 9, 12])), '3월 등 4달');
  });

  test('writes a stretch with how long it was', () {
    expect(
      DutyYearWords.stretch((
        from: dutyDate('2026-12-20'),
        to: dutyDate('2026-12-22'),
        days: 3,
      )),
      '12월 20–22일, 3일',
    );
    expect(
      DutyYearWords.stretch((
        from: dutyDate('2026-11-29'),
        to: dutyDate('2026-12-02'),
        days: 4,
      )),
      '11월 29일–12월 2일, 4일',
    );
  });

  test('spreads the hours over the days that are known', () {
    // Five shifts of eight hours in a week.
    final roster = dutyRoster('2026-12-07', 'D D D D D O O');
    expect(DutyYearWords.hoursPerWeek(DutyYearSummary.of(roster, 2026)), '40');
  });

  test('writes the holidays down with the duty on each', () {
    final roster = dutyRoster('2027-02-06', 'D O V N');
    final text = DutyYearWords.holidaysAsText(
      DutyYearSummary.of(roster, 2027),
      roster,
    );
    expect(
      text,
      '2027년 공휴일 4일 중 2일 근무\n'
      '설날 2/6 데이, 2/7 오프, 2/8 연차, 2/9 나이트',
    );
    expect(DutyType.builtInById['V']!.name, '연차');
  });
}
