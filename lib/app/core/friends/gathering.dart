import 'package:duty_it/app/core/friends/friend.dart';

/// Those who have their first day at work on one [day], which is null for
/// whoever has not said.
typedef FirstDay = ({DateTime? day, List<Friend> friends, bool hasMe});

/// Friends who came together in one room, and can tell each other when they
/// start to work.
extension Gathering on FriendGroup {
  /// Everybody in it by their first day, those without one last. [friends] are
  /// all I have.
  List<FirstDay> firstDaysOf(Iterable<Friend> friends) {
    final days = <DateTime?, List<Friend>>{startOn: []};
    for (final friend in friends) {
      if (!friendIds.contains(friend.id)) continue;
      (days[startDates[friend.id]] ??= []).add(friend);
    }
    return [
      for (final MapEntry(key: day, value: friends) in days.entries)
        (day: day, friends: friends, hasMe: day == startOn),
    ]..sort(
      (a, b) => switch ((a.day, b.day)) {
        (final a?, final b?) => a.compareTo(b),
        (null, null) => 0,
        (null, _) => 1,
        (_, null) => -1,
      },
    );
  }

  /// Whether anybody in it has said when they start.
  bool get hasFirstDays => startOn != null || startDates.isNotEmpty;

  /// Says that [names] have their first day on mine, if there are any.
  static String? alongside(List<String> names) => switch (names) {
    [] => null,
    [final name] => '$name님도 같은 날이에요',
    _ => '같은 날 시작하는 사람이 ${names.length}명이에요',
  };

  /// Those with first days in front, then the latest.
  static List<FriendGroup> among(Iterable<FriendGroup> groups) =>
      groups.where((group) => group.isGathering).toList()..sort(
        (a, b) => a.hasFirstDays == b.hasFirstDays
            ? b.id.compareTo(a.id)
            : a.hasFirstDays
            ? -1
            : 1,
      );
}
