import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/plans/plan_draft.dart';
import 'package:duty_it/app/modules/plans/plan_examples.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  final roster = dutyRoster('2026-12-01', 'D D E E O N N O O D D E O O');

  test('a nurse reads of the next day off, not of tomorrow', () {
    expect(
      planExamples(
        today: dutyDate('2026-12-05'),
        opened: dutyDate('2026-12-05'),
        roster: roster,
      ),
      ['8일 저녁 7시 동기 모임', '내일 2시 영화', '12월 14일 부산 1박 2일'],
    );
  });

  test('others read of what they do', () {
    expect(
      planExamples(
        today: dutyDate('2026-12-29'),
        opened: dutyDate('2026-12-29'),
      ),
      ['1월 2일 2시 병원 견학', '내일 저녁 7시 영화', '1월 7일 부산 1박 2일'],
    );
  });

  test('a day that is over is not begun from', () {
    expect(
      planExamples(
        today: dutyDate('2026-12-20'),
        opened: dutyDate('2026-11-03'),
      ).first,
      '12월 24일 2시 병원 견학',
    );
  });

  test('each is read as it stands there', () {
    for (final roster in [null, roster, DutyRoster.empty]) {
      for (var i = 0; i < 800; i++) {
        final today = DutyRoster.dayAfter(dutyDate('2026-12-01'), i);
        for (final opened in [
          today,
          DutyRoster.dayAfter(today, 40),
          DutyRoster.dayAfter(today, -40),
        ]) {
          final [first, tomorrow, trip] = [
            for (final example in planExamples(
              today: today,
              opened: opened,
              roster: roster,
            ))
              PlanDraft.on(opened, today: today).write(example).plan(),
          ];
          final from = opened.isBefore(today) ? today : opened;
          final reason = 'on $today for $opened';
          expect(first.title, roster == null ? '병원 견학' : '동기 모임');
          expect(first.start, (roster == null ? 14 : 19) * 60, reason: reason);
          expect(first.day.isAfter(from), isTrue, reason: reason);
          expect(
            first.day.difference(from).inDays,
            lessThanOrEqualTo(16),
            reason: reason,
          );
          expect(tomorrow.title, '영화');
          expect(tomorrow.day, DutyRoster.dayAfter(today, 1), reason: reason);
          expect(trip.title, '부산');
          expect(trip.nights, 1);
          expect(trip.day, DutyRoster.dayAfter(from, 9), reason: reason);
        }
      }
    }
  });
}
