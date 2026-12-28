import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/gathering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

Friend _friend(int id) =>
    Friend(id: id, name: '친구$id', visibleFrom: dutyDate('2026-12-01'));

FriendGroup _group(
  int id, {
  List<int> friends = const [1, 2, 3, 4],
  bool isGathering = true,
  String? mine,
  Map<int, String> theirs = const {},
}) => FriendGroup(
  id: id,
  name: '모임$id',
  friendIds: friends,
  isGathering: isGathering,
  startOn: mine == null ? null : dutyDate(mine),
  startDates: {
    for (final MapEntry(key: friend, value: day) in theirs.entries)
      friend: dutyDate(day),
  },
);

void main() {
  final friends = [for (var id = 1; id <= 5; id++) _friend(id)];

  List<(DateTime?, List<int>, bool)> daysOf(FriendGroup group) => [
    for (final (:day, :friends, :hasMe) in group.firstDaysOf(friends))
      (day, [for (final friend in friends) friend.id], hasMe),
  ];

  test('those who have not said when they start come last', () {
    final [first, second, last] = daysOf(
      _group(
        1,
        mine: '2027-03-02',
        theirs: {1: '2027-03-02', 3: '2027-01-04', 4: '2027-01-04'},
      ),
    );
    expect(first.$1, dutyDate('2027-01-04'));
    expect(first.$2, [3, 4]);
    expect(first.$3, isFalse);
    expect(second.$1, dutyDate('2027-03-02'));
    expect(second.$2, [1]);
    expect(second.$3, isTrue);
    expect(last.$1, isNull);
    expect(last.$2, [2]);
    expect(last.$3, isFalse);
  });

  test('I am there even with nobody else on my day', () {
    final [mine, rest] = daysOf(_group(1, mine: '2027-01-04'));
    expect((mine.$2.length, mine.$3), (0, true));
    expect((rest.$2.length, rest.$3), (4, false));
    expect(daysOf(_group(1)).single.$3, isTrue);
  });

  test('those that say when somebody starts are in front, then the latest', () {
    final groups = [
      _group(1),
      _group(2, theirs: {1: '2027-01-04'}),
      _group(3),
      _group(4, isGathering: false),
      _group(5, mine: '2027-01-04'),
    ];
    expect(
      [for (final group in Gathering.among(groups)) group.id],
      [5, 2, 3, 1],
    );
  });

  test('who starts with me is named while it is one', () {
    expect(Gathering.alongside([]), isNull);
    expect(Gathering.alongside(['김서연']), '김서연님도 같은 날이에요');
    expect(Gathering.alongside(['김서연', '박지우']), '같은 날 시작하는 사람이 2명이에요');
  });
}
