import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// Which friends the page about them is on, or that it is on the ward.
@immutable
class FriendScope {
  const FriendScope._({
    this.groupId,
    this.isFavorites = false,
    this.isWard = false,
  });
  const FriendScope.group(int id) : this._(groupId: id);

  static const everyone = FriendScope._();
  static const favorites = FriendScope._(isFavorites: true);
  static const ward = FriendScope._(isWard: true);

  final int? groupId;
  final bool isFavorites;
  final bool isWard;

  bool get isEveryone => this == everyone;

  /// Itself while there still is such a thing, or everyone.
  FriendScope within(FriendBook book, {bool hasWard = false}) {
    if (isWard) return hasWard ? this : everyone;
    if (groupId case final id?) return book.group(id) == null ? everyone : this;
    return isFavorites && !book.friends.any((friend) => friend.isFavorite)
        ? everyone
        : this;
  }

  List<Friend> friendsIn(FriendBook book) {
    if (isWard) return const [];
    final ids = groupId == null ? null : {...?book.group(groupId!)?.friendIds};
    return [
      for (final friend in book.friends)
        if (ids?.contains(friend.id) ?? (!isFavorites || friend.isFavorite))
          friend,
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is FriendScope &&
      other.groupId == groupId &&
      other.isFavorites == isFavorites &&
      other.isWard == isWard;

  @override
  int get hashCode => Object.hash(groupId, isFavorites, isWard);
}

/// How the page about friends is being looked at. It outlives the page, which
/// goes whenever another tab comes forward.
class FriendsLook {
  /// Null until one is picked: then it is on whatever there is.
  final scope = Rxn<FriendScope>();

  /// Those whose rosters are not laid over mine. Friends who come later are.
  final leftOut = <int>{}.obs;

  /// The day the most of us can meet on, until another is picked.
  final day = Rxn<DateTime>();

  /// Everybody's roster rather than the days to meet on.
  final showsRosters = false.obs;
  final sortsByDuty = false.obs;

  /// How many rosters stand under one another before more are asked for.
  final rows = firstRows.obs;
  static const firstRows = 11;

  /// The day of the ward that is looked at, null for the one that is on.
  final wardDay = Rxn<DateTime>();

  /// The first day of the month whose roster of the ward is looked at, null
  /// for this one.
  final wardMonth = Rxn<DateTime>();

  /// Everybody in the ward has their line, however many there are.
  final showsWholeWard = false.obs;

  /// The page has yet to be moved to [wardMonth], which somebody came for.
  bool isWardMonthDue = false;

  /// Goes to the ward, and there to its roster of a [month] if that is what
  /// it is about.
  void openWard({DateTime? month}) {
    open(FriendScope.ward);
    wardMonth.value = month;
    isWardMonthDue = month != null;
  }

  void open(FriendScope next) {
    isWardMonthDue = false;
    scope.value = next;
    day.value = null;
    rows.value = firstRows;
    wardDay.value = null;
    wardMonth.value = null;
    showsWholeWard.value = false;
  }
}
