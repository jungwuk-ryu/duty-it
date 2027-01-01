import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_rest_check.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/sample_roster.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  /// Every day of four weeks, at the ends of months and of a year too.
  final days = [
    for (var i = 0; i < 28; i++) DutyRoster.dayAfter(dutyDate('2026-12-20'), i),
  ];

  test('has a day off today and a duty in the morning', () {
    for (final today in days) {
      final roster = SampleRoster.around(today);
      expect(roster.typeOn(today)!.isOff, isTrue);
      final next = roster.shiftAfter(today)!;
      expect(next.day, DutyRoster.dayAfter(today));
      expect(next.type.id, 'D');
    }
  });

  test('is one nobody would be sorry for', () {
    for (final today in days) {
      final roster = SampleRoster.around(today);
      for (var back = -1; back <= 1; back++) {
        final month = DateTime.utc(today.year, today.month + back);
        expect(DutyRestCheck.of(roster, month).gaps, isEmpty);
        final summary = DutyMonthSummary.of(roster, month);
        expect(summary.knownDays, summary.days);
        expect(summary.restDays, inInclusiveRange(8, 12));
      }
    }
  });

  test('comes into its month day by day', () {
    final today = dutyDate('2026-12-08');
    final whole = SampleRoster.around(today);
    final some = SampleRoster.upTo(whole, today, 3);
    expect(some.typeOn(dutyDate('2026-12-03')), isNotNull);
    expect(some.typeOn(dutyDate('2026-12-04')), isNull);
    expect(some.typeOn(dutyDate('2026-11-30')), isNotNull);
    expect(some.typeOn(dutyDate('2027-01-01')), isNotNull);
    expect(SampleRoster.upTo(whole, today, 31).days, whole.days);
  });
}
