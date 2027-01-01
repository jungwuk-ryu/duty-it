import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:flutter/foundation.dart';

/// On how many days of a year somebody and a friend were both off.
@immutable
class RestTogether {
  const RestTogether._(this.friend, this.days, this.since);

  /// Counts the days of [year] up to [until] that are free on my roster [mine]
  /// and among the [daysOff] of each friend. The one with the most comes first,
  /// and one there is no such day with not at all.
  static List<RestTogether> inYear(
    int year, {
    required DutyRoster mine,
    required DateTime until,
    required Map<Friend, Set<DateTime>> daysOff,
  }) {
    final first = DateTime.utc(year);
    final last = DateTime.utc(year, 12, 31);
    final myDaysOff = SharedRoster.of(
      mine,
      from: first,
      to: until.isBefore(last) ? until : last,
    ).freeDays;
    final found = <RestTogether>[];
    for (final MapEntry(key: friend, value: theirs) in daysOff.entries) {
      final days = myDaysOff.where(theirs.contains).length;
      if (days == 0) continue;
      final since = friend.visibleFrom;
      found.add(._(friend, days, since.isAfter(first) ? since : null));
    }
    return found..sort((a, b) {
      final byDays = b.days.compareTo(a.days);
      return byDays != 0 ? byDays : a.friend.name.compareTo(b.friend.name);
    });
  }

  final Friend friend;
  final int days;

  /// The first day the two see of each other, where that is within the year.
  final DateTime? since;

  @override
  String toString() => 'RestTogether($friend $days since $since)';
}
