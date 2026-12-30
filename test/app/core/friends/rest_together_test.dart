import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/rest_together.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  Friend friend(int id, String name, {String since = '2026-01-01'}) =>
      Friend(id: id, name: name, visibleFrom: dutyDate(since));
  final (seoyeon, jiu) = (friend(1, '서연'), friend(2, '지우'));

  /// The days somebody has off who works [ids] from [first] on.
  Set<DateTime> daysOff(String first, String ids) => SharedRoster.of(
    dutyRoster(first, ids),
    from: dutyDate(first),
    to: dutyDate('2027-12-31'),
  ).freeDays;

  /// Mine and theirs from [first] on.
  List<RestTogether> found(
    String mine,
    Map<Friend, String> theirs, {
    String first = '2026-12-08',
    String until = '2026-12-31',
    int year = 2026,
  }) => RestTogether.inYear(
    year,
    mine: dutyRoster(first, mine),
    until: dutyDate(until),
    daysOff: {
      for (final MapEntry(key: friend, value: ids) in theirs.entries)
        friend: daysOff(first, ids),
    },
  );

  test('counts the days both are off, the most first', () {
    final all = found('O O D O O', {seoyeon: 'O D O D O', jiu: 'O O D D O'});
    expect(all.map((one) => (one.friend.name, one.days)), [
      ('지우', 3),
      ('서연', 2),
    ]);
  });

  test('goes by the name where the days are the same', () {
    final all = found('O O', {jiu: 'O D', seoyeon: 'D O'});
    expect(all.map((one) => one.friend.name), ['서연', '지우']);
  });

  test('leaves out a day that begins with the sleep after a night', () {
    expect(found('N O O', {seoyeon: 'D O O'}).single.days, 1);
    expect(found('D O O', {seoyeon: 'N O O'}).single.days, 1);
    // The night may be one of the year before.
    expect(
      found('N O O', {seoyeon: 'D O O'}, first: '2025-12-31').single.days,
      1,
    );
  });

  test('leaves out who was never off with me', () {
    expect(found('O D', {seoyeon: 'D O', jiu: 'O D'}).single.friend, jiu);
    expect(found('- -', {seoyeon: 'O O'}), isEmpty);
  });

  test('counts no day that is still to come', () {
    const theirs = 'O O O';
    expect(
      found('O O O', {seoyeon: theirs}, until: '2026-12-09').single.days,
      2,
    );
    expect(
      found('O O O', {seoyeon: theirs}, year: 2027, until: '2026-12-31'),
      isEmpty,
    );
  });

  test('keeps to its year', () {
    List<RestTogether> of(int year) => found(
      'O O O O',
      {seoyeon: 'O O O O'},
      first: '2026-12-30',
      until: '2027-12-31',
      year: year,
    );
    expect(of(2025), isEmpty);
    expect(of(2026).single.days, 2);
    expect(of(2027).single.days, 2);
  });

  test('tells since when, where that is within the year', () {
    final late = friend(3, '하은', since: '2026-11-01');
    final all = found('O', {seoyeon: 'O', late: 'O'});
    expect(
      {for (final one in all) one.friend.name: one.since},
      {'서연': null, '하은': dutyDate('2026-11-01')},
    );
  });
}
