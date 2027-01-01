import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/free_time.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

/// A day, and the friends I could meet on it.
@immutable
class MeetingDay {
  const MeetingDay({
    required this.day,
    required this.mine,
    required this.isKnown,
    this.whole = const [],
    this.part = const [],
  });

  final DateTime day;

  final DutyType? mine;

  /// Whether my own duty and its hours are. Until then nobody is said to be
  /// free with me, nor that nobody is.
  final bool isKnown;

  /// Those who have the whole day off, as I do.
  final List<Friend> whole;

  /// Those I have some hours with.
  final List<({Friend friend, FreeTime time})> part;

  bool get hasAnybody => whole.isNotEmpty || part.isNotEmpty;
}

/// My roster beside those of friends, from the moment it is.
class Together {
  Together({
    required DateTime now,
    required this._roster,
    required this.rosters,
  }) : today = AppUtils.calendarDay(now),
       _minute = now.hour * 60 + now.minute;

  /// So many days are laid side by side, from today on.
  static const daysAhead = 14;

  final DateTime today;
  final int _minute;
  final DutyRoster _roster;

  /// What friends show, by their number.
  final Map<int, SharedRoster> rosters;

  late final days = [
    for (var i = 0; i < daysAhead; i++) DutyRoster.dayAfter(today, i),
  ];

  /// Mine as a friend sees it. The night before today is slept off today.
  late final SharedRoster mine = SharedRoster.of(
    _roster,
    from: DutyRoster.dayAfter(today, -1),
    to: _roster.lastDay ?? today,
  );

  SharedRoster rosterOf(int id) => rosters[id] ?? SharedRoster.empty;

  /// The time all of the friends [ids] and I have on [day].
  Freedom on(DateTime day, Iterable<int> ids) =>
      _with(mine.freedomOn(day), day, ids);

  Freedom _with(Freedom own, DateTime day, Iterable<int> ids) => Freedom.ofAll([
    own,
    for (final id in ids) rosterOf(id).freedomOn(day),
  ], fromNow: day == today ? _minute : null);

  /// Whether my roster tells enough of the coming days to look for time in.
  bool get knowsMine => days.any((day) => mine.freedomOn(day).isKnown);

  /// The first of the coming days all of [ids] and I have time on.
  ({DateTime day, FreeTime time})? firstWith(Iterable<int> ids) {
    for (final day in days) {
      if (on(day, ids).time case final time?) return (day: day, time: time);
    }
    return null;
  }

  /// Which of [friends] I could meet on [day].
  MeetingDay meetingOn(DateTime day, Iterable<Friend> friends) {
    final whole = <Friend>[];
    final part = <({Friend friend, FreeTime time})>[];
    final own = mine.freedomOn(day);
    if (own.time != null) {
      for (final friend in friends) {
        final time = _with(own, day, [friend.id]).time;
        if (time == null) continue;
        time.isWholeDay
            ? whole.add(friend)
            : part.add((friend: friend, time: time));
      }
    }
    return MeetingDay(
      day: day,
      mine: mine.typeOn(day),
      isKnown: own.isKnown,
      whole: whole,
      part: part,
    );
  }

  /// The day most can come together on: for all of it first, then for some
  /// hours. Today is too late to ask many. Null when nobody can.
  static MeetingDay? best(Iterable<MeetingDay> days) {
    MeetingDay? best;
    for (final day in days.skip(1)) {
      if (!day.hasAnybody) continue;
      if (best == null ||
          day.whole.length > best.whole.length ||
          day.whole.length == best.whole.length &&
              day.part.length > best.part.length) {
        best = day;
      }
    }
    return best;
  }
}
