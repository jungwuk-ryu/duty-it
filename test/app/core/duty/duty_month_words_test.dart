import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_month_words.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// Whole months from September 2026 on, each as its nights and days off; the
/// rest are days.
DutyRoster _months(List<(int nights, int off)> months) {
  final ids = <String>[];
  for (final (index, (nights, off)) in months.indexed) {
    final days = DutyRoster.daysIn(DateTime.utc(2026, 9 + index));
    ids.addAll([
      for (var day = 0; day < days; day++)
        day < nights
            ? 'N'
            : day < nights + off
            ? 'O'
            : 'D',
    ]);
  }
  return dutyRoster('2026-09-01', ids.join(' '));
}

void main() {
  final december = dutyDate('2026-12-01');

  String headline(DutyRoster roster, {bool previous = false}) =>
      DutyMonthWords.headline(
        DutyMonthSummary.of(roster, december),
        previous
            ? DutyMonthReference.previous(roster, december)
            : DutyMonthReference.average(roster, december),
      );

  test('says how a month differs from the usual', () {
    expect(
      headline(_months([(6, 10), (6, 10), (6, 10), (6, 11)])),
      '나이트 6번, 평소만큼\n쉬는 날 11일, 평소보다 1일 많음',
    );
    expect(
      headline(_months([(4, 10), (4, 10), (4, 10), (7, 8)])),
      '나이트 7번, 평소보다 3번 많음\n쉬는 날 8일, 평소보다 2일 적음',
    );
  });

  test('calls less than a day of difference the same', () {
    // Usually five and a half nights.
    expect(
      headline(_months([(5, 10), (6, 10), (5, 10), (6, 10)])),
      '나이트 6번, 쉬는 날 10일\n둘 다 평소만큼',
    );
  });

  test('or from the month before', () {
    expect(
      headline(_months([(2, 9), (3, 9), (6, 10), (6, 9)]), previous: true),
      '나이트 6번, 지난달과 같음\n쉬는 날 9일, 지난달보다 1일 적음',
    );
    expect(
      headline(_months([(2, 9), (3, 9), (6, 10), (4, 10)]), previous: true),
      '나이트 4번, 지난달보다 2번 적음\n쉬는 날 10일, 지난달과 같음',
    );
  });

  test('holds only a whole month against others', () {
    final full = _months([(6, 10), (6, 10), (6, 10)]);
    final started = dutyRoster('2026-12-01', 'N N O O D');
    final roster = DutyRoster(
      types: const {},
      days: {...full.days, ...started.days},
    );
    expect(headline(roster), '나이트 2번, 쉬는 날 2일');
    expect(headline(dutyRoster('2026-12-01', 'N O D')), '나이트 1번, 쉬는 날 1일');
  });
}
