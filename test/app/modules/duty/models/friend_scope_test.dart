import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/duty_rosters.dart';

void main() {
  Friend friend(int id, String name, {bool isFavorite = false}) => Friend(
    id: id,
    name: name,
    isFavorite: isFavorite,
    visibleFrom: dutyDate('2026-12-01'),
  );

  FriendBook book({
    bool hasFavorite = true,
    List<FriendGroup> groups = const [],
  }) => FriendBook(
    friends: [
      friend(1, '서연', isFavorite: hasFavorite),
      friend(2, '지우'),
      friend(3, '하은'),
    ],
    groups: groups,
  );

  List<String> namesIn(FriendScope scope, FriendBook book) => [
    for (final friend in scope.friendsIn(book)) friend.name,
  ];

  test('takes in everybody, the favorites or a group', () {
    final friends = book(
      groups: const [
        FriendGroup(id: 7, name: '동기', friendIds: [3, 2, 99]),
      ],
    );
    expect(namesIn(FriendScope.everyone, friends), ['서연', '지우', '하은']);
    expect(namesIn(FriendScope.favorites, friends), ['서연']);
    // Whoever is no friend any more is left out.
    expect(namesIn(const FriendScope.group(7), friends), ['지우', '하은']);
  });

  test('falls back to everybody once there is no such thing', () {
    const group = FriendScope.group(7);
    expect(group.within(book()), FriendScope.everyone);
    expect(
      FriendScope.favorites.within(book(hasFavorite: false)),
      FriendScope.everyone,
    );
    expect(FriendScope.favorites.within(book()), FriendScope.favorites);
  });

  test('looks afresh at what is opened next', () {
    final look = FriendsLook()
      ..day.value = dutyDate('2026-12-13')
      ..rows.value = 40
      ..leftOut.add(2);
    look.open(const FriendScope.group(7));
    expect(look.day.value, isNull);
    expect(look.rows.value, FriendsLook.firstRows);
    expect(look.leftOut, {2});
  });
}
