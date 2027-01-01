import 'package:duty_it/app/core/plans/plan.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  group('what a calendar has from one time to another', () {
    Plan lasting(String from, String to, {bool isAllDay = false}) =>
        Plan.lasting(
          '일정',
          from: dutyTime(from),
          to: dutyTime(to),
          isAllDay: isAllDay,
        );

    test('is on its day, with its hours', () {
      final plan = lasting('2026-12-10 14:00', '2026-12-10 15:30');
      expect(plan.day, dutyDate('2026-12-10'));
      expect((plan.nights, plan.start, plan.end), (0, 840, 930));
      final long = lasting('2026-12-10 08:00', '2026-12-10 22:00');
      expect((long.nights, long.start, long.end), (0, 480, 1320));
    });

    test('belongs to the day it begins on, even past midnight', () {
      final late = lasting('2026-12-10 21:00', '2026-12-11 01:00');
      expect(late.day, dutyDate('2026-12-10'));
      expect((late.nights, late.start, late.end), (0, 1260, 1500));
      expect(late.to, dutyTime('2026-12-11 01:00'));
    });

    test(
      'has nothing to do with the day after when it is over at midnight',
      () {
        final late = lasting('2026-12-10 08:00', '2026-12-11 00:00');
        expect((late.nights, late.start, late.end), (0, 480, 1440));
        final short = lasting('2026-12-10 20:00', '2026-12-11 00:00');
        expect((short.nights, short.end), (0, 1440));
        final days = lasting(
          '2026-12-10 00:00',
          '2026-12-12 00:00',
          isAllDay: true,
        );
        expect((days.nights, days.start, days.end), (1, null, null));
      },
    );

    test('takes several days where it goes on through the night', () {
      final camp = lasting('2026-12-10 18:00', '2026-12-11 11:00');
      expect((camp.nights, camp.start, camp.end), (1, 1080, 660));
      expect(camp.to, dutyTime('2026-12-11 11:00'));
      final whole = lasting(
        '2026-12-10 00:00',
        '2026-12-12 23:59',
        isAllDay: true,
      );
      expect((whole.nights, whole.isAllDay), (2, true));
    });

    test('may be over as it begins', () {
      final moment = lasting('2026-12-10 09:00', '2026-12-10 09:00');
      expect((moment.nights, moment.start, moment.end), (0, 540, 540));
    });
  });
}
