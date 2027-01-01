import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  Friend friend(int id, String name) =>
      Friend(id: id, name: name, visibleFrom: dutyDate('2026-12-01'));
  final (seoyeon, jiu) = (friend(1, '서연'), friend(2, '지우'));

  /// Mine and theirs from the 8th on, a Tuesday.
  Together together(
    String mine,
    Map<int, String> theirs, {
    String now = '2026-12-08 12:00',
  }) => Together(
    now: dutyTime(now),
    roster: dutyRoster('2026-12-08', mine),
    rosters: {
      for (final MapEntry(key: id, value: ids) in theirs.entries)
        id: SharedRoster.of(
          dutyRoster('2026-12-08', ids),
          from: dutyDate('2026-12-08'),
          to: dutyDate('2026-12-31'),
        ),
    },
  );

  test('lays two weeks side by side, from today on', () {
    final days = together('O', {}).days;
    expect(days, hasLength(14));
    expect(days.first, dutyDate('2026-12-08'));
    expect(days.last, dutyDate('2026-12-21'));
  });

  test('finds the first day everybody has off', () {
    final all = together('E O O D O', {1: 'D O D D O', 2: 'N N N O O'});
    final one = all.firstWith([1])!;
    expect(one.day, dutyDate('2026-12-09'));
    expect(one.time.isWholeDay, isTrue);
    final both = all.firstWith([1, 2])!;
    expect(both.day, dutyDate('2026-12-11'));
    expect(both.time.isWholeDay, isFalse);
    // On the way home from a day shift.
    expect(both.time.from, 15 * 60 + 40);
  });

  test('counts what is left of today', () {
    const theirs = {1: 'D O'};
    expect(together('D O', theirs).firstWith([1])!.day, dutyDate('2026-12-08'));
    expect(
      together('D O', theirs, now: '2026-12-08 21:30').firstWith([1])!.day,
      dutyDate('2026-12-09'),
    );
  });

  test('takes a duty for unknown, not for free', () {
    final one = together('O O', {1: '- O'});
    expect(one.on(dutyDate('2026-12-08'), [1]).isKnown, isFalse);
    expect(one.firstWith([1])!.day, dutyDate('2026-12-09'));
    // Nobody laid open a roster yet.
    expect(one.on(dutyDate('2026-12-08'), [7]).isKnown, isFalse);
  });

  test('says who could come on a day', () {
    final many = together('D O', {1: 'D O', 2: 'D D'});
    final day = many.meetingOn(dutyDate('2026-12-09'), [seoyeon, jiu]);
    expect([for (final friend in day.whole) friend.name], ['서연']);
    expect([for (final (friend: it, time: _) in day.part) it.name], ['지우']);
    expect(day.isKnown, isTrue);
  });

  test('says of nobody that they could come while mine is not known', () {
    final many = together('D -', {1: 'D O'});
    final day = many.meetingOn(dutyDate('2026-12-09'), [seoyeon]);
    expect(day.isKnown, isFalse);
    expect(day.hasAnybody, isFalse);
    expect(together('', {1: 'O O'}).knowsMine, isFalse);
  });

  test('picks the day most have off, and never today', () {
    final many = together('O O O O', {1: 'O O D O', 2: 'O D D O'});
    MeetingDay on(String day) => many.meetingOn(dutyDate(day), [seoyeon, jiu]);
    final days = [for (final day in many.days) on(_iso(day))];
    expect(days.first.whole, hasLength(2));
    expect(Together.best(days)!.day, dutyDate('2026-12-11'));
    expect(Together.best([days.first]), isNull);
  });
}

String _iso(DateTime day) => day.toIso8601String().split('T').first;
