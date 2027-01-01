import 'package:duty_it/app/core/decor/d_day_count.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

DDay _to(String date) => DDay(date: dutyDate(date), name: '강릉 여행');

void main() {
  DDayCount nurse(
    String to, {
    String now = '2026-12-07 12:00',
    String ids = 'D E N N O O D',
    List<DutyType> types = const [],
  }) => DDayCount.onRoster(
    _to(to),
    now: dutyTime(now),
    roster: dutyRoster('2026-12-07', ids, types: types),
  );

  test('counts the shifts until then rather than the days', () {
    final count = nurse('2026-12-13');
    expect(count.days, 6);
    expect(count.steps.map((step) => step.kind), [
      DDayStepKind.work,
      DDayStepKind.work,
      DDayStepKind.work,
      DDayStepKind.work,
      DDayStepKind.off,
      DDayStepKind.off,
    ]);
    expect(count.steps.first.duty, DutyKind.day);
    expect(count.headline, '까지 근무 4번');
    expect(count.note, '6일 뒤');
    expect(count.summary, '근무 4번 · 6일 뒤');
  });

  test("leaves out today's once it is over", () {
    // The day shift ends at three.
    expect(nurse('2026-12-13', now: '2026-12-07 14:59').headline, '까지 근무 4번');
    final after = nurse('2026-12-13', now: '2026-12-07 15:00');
    expect(after.headline, '까지 근무 3번');
    expect(after.steps.first, (kind: DDayStepKind.worked, duty: DutyKind.day));
  });

  test('says so when there is nothing but rest', () {
    final count = nurse('2026-12-13', now: '2026-12-11 09:00');
    expect(count.headline, '까지 계속 쉬어요');
    expect(count.note, '2일 뒤');
    expect(nurse('2026-12-12', now: '2026-12-11 09:00').note, '내일');
  });

  test('says how many days, where the roster does not reach', () {
    final some = nurse('2026-12-20');
    expect(some.headline, '까지 13일');
    expect(some.note, '정해진 근무 5번');
    expect(some.steps.last.kind, DDayStepKind.unknown);
    final none = nurse('2027-01-20', now: '2027-01-10 09:00');
    expect(none.headline, '까지 10일');
    expect(none.note, '근무표를 넣으면 근무도 세어요');
  });

  test('tells standby apart from shifts', () {
    const call = DutyType(
      id: 'c',
      letter: '콜',
      name: '온콜',
      kind: DutyKind.call,
      startMinute: 0,
      endMinute: 1440,
    );
    final both = nurse('2026-12-10', ids: 'D c O', types: [call]);
    expect(both.headline, '까지 근무 1번');
    expect(both.note, '3일 뒤 · 대기 1번');
    final only = nurse('2026-12-10', ids: 'c O c', types: [call]);
    expect(only.headline, '까지 대기 2번');
    expect(only.note, '3일 뒤');
  });

  test('is there on the day itself', () {
    final count = nurse('2026-12-07');
    expect(count.steps, isEmpty);
    expect(count.showsSteps, isFalse);
    expect(count.headline, isEmpty);
    expect(count.note, '오늘이에요');
    expect(count.summary, '오늘이에요');
  });

  test('has a mark for each day for five weeks', () {
    expect(nurse('2027-01-11').showsSteps, isTrue);
    expect(nurse('2027-01-12').showsSteps, isFalse);
  });

  test('counts what is due before then for people without a roster', () {
    DDayCount student(Map<String, int> deadlines) => DDayCount.onPlans(
      _to('2026-12-29'),
      now: dutyTime('2026-12-20 12:00'),
      deadlinesOn: (day) =>
          {
            for (final MapEntry(key: date, value: count) in deadlines.entries)
              dutyDate(date): count,
          }[day] ??
          0,
    );
    final two = student({'2026-12-22': 2, '2026-12-28': 1, '2026-12-29': 4});
    expect(two.headline, '까지 9일');
    expect(two.note, '그 전에 마감 3개');
    expect(two.steps[2].kind, DDayStepKind.deadline);
    expect(two.steps[3].kind, DDayStepKind.nothing);
    expect(student({}).note, '12월 29일');
  });

  test('does not ask what is due on the way to a day far off', () {
    final asked = <DateTime>[];
    DDayCount until(String date) => DDayCount.onPlans(
      _to(date),
      now: dutyTime('2026-12-07 12:00'),
      deadlinesOn: (day) {
        asked.add(day);
        return 1;
      },
    );
    final near = until('2027-01-11');
    expect(asked, hasLength(DDayCount.mostSteps));
    expect(near.deadlines, DDayCount.mostSteps);
    asked.clear();
    final far = until('2027-01-12');
    expect(asked, isEmpty);
    expect(far.deadlines, 0);
    expect(far.days, 36);
    expect(far.headline, '까지 36일');
    expect(far.note, '1월 12일');
  });
}
