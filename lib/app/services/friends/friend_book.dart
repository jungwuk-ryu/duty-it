import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/hangul_search.dart';
import 'package:flutter/foundation.dart';

/// Friends and all there is with them, as the server told of it at [at]. An
/// answer makes another one; this one never changes.
@immutable
class FriendBook {
  const FriendBook({
    this.friends = const [],
    this.groups = const [],
    this.requests = const FriendRequests(),
    this.meetups = const Meetups(),
    this.rosters = const {},
    this.at,
  });

  /// Reads what was kept on the phone. Requests are not: they may be answered
  /// from anywhere, and are of no use without the server.
  factory FriendBook.fromValue(Map<String, dynamic> value) {
    List<T> read<T>(String name, T Function(Map<String, dynamic>) of) => [
      for (final item in (value[name] as List).cast<Map<String, dynamic>>())
        of(item),
    ];
    return FriendBook(
      friends: read('friends', Friend.fromValue),
      groups: read('groups', FriendGroup.fromValue),
      meetups: Meetups.fromValue(value['meetups'] as Map<String, dynamic>),
      rosters: {
        for (final MapEntry(key: id, value: roster)
            in (value['rosters'] as Map<String, dynamic>).entries)
          int.parse(id): SharedRoster.fromValue(roster as Map<String, dynamic>),
      },
      at: DateTime.fromMillisecondsSinceEpoch(value['at'] as int),
    );
  }

  /// Favorites first, then by name.
  final List<Friend> friends;
  final List<FriendGroup> groups;
  final FriendRequests requests;
  final Meetups meetups;

  /// What each friend shows, by their number.
  final Map<int, SharedRoster> rosters;

  /// Null until the server answered for the first time.
  final DateTime? at;

  Friend? friend(int id) =>
      friends.where((friend) => friend.id == id).firstOrNull;

  FriendGroup? group(int id) =>
      groups.where((group) => group.id == id).firstOrNull;

  SharedRoster rosterOf(int id) => rosters[id] ?? SharedRoster.empty;

  /// Whether [query] is part of the name of [friend] or of a group they are in,
  /// or its first letters.
  bool finds(String query, Friend friend) =>
      HangulSearch.finds(query, friend.name) ||
      groupsOf(friend.id).any((group) => HangulSearch.finds(query, group.name));

  /// The groups somebody is in.
  Iterable<FriendGroup> groupsOf(int id) =>
      groups.where((group) => group.friendIds.contains(id));

  static List<Friend> sorted(Iterable<Friend> friends) =>
      friends.toList()..sort((a, b) {
        if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
        final byName = a.name.compareTo(b.name);
        return byName != 0 ? byName : a.id.compareTo(b.id);
      });

  FriendBook copyWith({
    Iterable<Friend>? friends,
    List<FriendGroup>? groups,
    FriendRequests? requests,
    Meetups? meetups,
    Map<int, SharedRoster>? rosters,
    DateTime? at,
  }) => FriendBook(
    friends: friends == null ? this.friends : sorted(friends),
    groups: groups ?? this.groups,
    requests: requests ?? this.requests,
    meetups: meetups ?? this.meetups,
    rosters: rosters ?? this.rosters,
    at: at ?? this.at,
  );

  /// Without the friend [id], wherever they were.
  FriendBook without(int id) => copyWith(
    friends: friends.where((friend) => friend.id != id),
    groups: [
      for (final group in groups)
        if (group.friendIds.contains(id))
          group.copyWith(
            friendIds: [
              for (final other in group.friendIds)
                if (other != id) other,
            ],
          )
        else
          group,
    ],
    meetups: Meetups(
      hosting: [
        for (final meetup in meetups.hosting)
          if (meetup.guests.any((guest) => guest.friendId != id))
            Meetup(
              day: meetup.day,
              isSettled: meetup.isSettled,
              freeFrom: meetup.freeFrom,
              freeUntil: meetup.freeUntil,
              guests: [
                for (final guest in meetup.guests)
                  if (guest.friendId != id) guest,
              ],
            ),
      ],
      invited: [
        for (final invitation in meetups.invited)
          if (invitation.friendId != id) invitation,
      ],
    ),
    rosters: {...rosters}..remove(id),
  );

  /// Without what was asked about [day].
  FriendBook withoutMeetup(DateTime day) => copyWith(
    meetups: Meetups(
      hosting: [
        for (final meetup in meetups.hosting)
          if (!AppUtils.isSameDay(meetup.day, day)) meetup,
      ],
      invited: meetups.invited,
    ),
  );

  Map<String, dynamic> toValue() => {
    'friends': [for (final friend in friends) friend.toValue()],
    'groups': [for (final group in groups) group.toValue()],
    'meetups': meetups.toValue(),
    'rosters': {
      for (final MapEntry(key: id, value: roster) in rosters.entries)
        '$id': roster.toValue(),
    },
    'at': at?.millisecondsSinceEpoch ?? 0,
  };
}
