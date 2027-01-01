import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_rest_check.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  final december = dutyDate('2026-12-01');

  test('a rested month has nothing to warn about', () {
    final check = DutyRestCheck.of(
      dutyRoster('2026-12-01', 'D D E E O O N N O O D'),
      december,
    );
    expect(check.gaps, isEmpty);
    expect(check.nightRuns, 1);
    expect(check.restedNightRuns, 1);
    expect(check.longShifts, isEmpty);
    expect(check.pressing(dutyTime('2026-12-03 09:00')), isNull);
  });

  test('counts a rest in the month of the duty after it', () {
    // An evening on the 30th of November, a day on the 1st.
    final roster = dutyRoster('2026-11-30', 'E D');
    expect(DutyRestCheck.of(roster, dutyDate('2026-11-01')).gaps, isEmpty);
    final gap = DutyRestCheck.of(roster, december).underElevenHours.single;
    expect(gap.rest, const Duration(hours: 8));
    expect(gap.after.day, december);
  });

  test('looks for two days of rest after two nights or more', () {
    // Off for a day after two nights; one night alone asks for nothing.
    final check = DutyRestCheck.of(
      dutyRoster('2026-12-01', 'N N O D D N O O E N N N O O D'),
      december,
    );
    expect(check.nightRuns, 2);
    expect(check.restedNightRuns, 1);
    expect(check.gaps.single.reason, ShortRest.afterNights);
    expect(check.gaps.single.nights, 2);
    expect(check.underElevenHours, isEmpty);
  });

  test('judges no rest whose end is not known', () {
    final check = DutyRestCheck.of(
      dutyRoster('2026-12-01', 'D N N O'),
      december,
    );
    expect(check.nightRuns, 0);
  });

  test('points at the rest ahead, or the last one', () {
    final check = DutyRestCheck.of(
      dutyRoster('2026-12-01', 'E D O E D O E D'),
      december,
    );
    DateTime? day(String now) => check.pressing(dutyTime(now))?.after.day;
    expect(day('2026-12-01 12:00'), dutyDate('2026-12-02'));
    // The one that began this morning is over.
    expect(day('2026-12-02 07:00'), dutyDate('2026-12-05'));
    expect(day('2026-12-20 12:00'), dutyDate('2026-12-08'));
  });

  test('a shift is long with its overtime', () {
    final check = DutyRestCheck.of(
      dutyRoster(
        '2026-12-01',
        'D D O',
        written: const {
          '2026-12-01': DutyDay(overtimeMinutes: 4 * 60),
          '2026-12-02': DutyDay(overtimeMinutes: 4 * 60 + 1),
          // Left over from a shift that became a day off.
          '2026-12-03': DutyDay(overtimeMinutes: 20 * 60),
        },
      ),
      december,
    );
    expect(check.longShifts, [dutyDate('2026-12-02')]);
  });
}
