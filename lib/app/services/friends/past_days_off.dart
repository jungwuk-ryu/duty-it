import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:get/get.dart';

/// What is known of a friend in the months gone by of a year: the days off up
/// to [to], as the server told of them at [at].
typedef _Told = ({Set<DateTime> daysOff, DateTime to, DateTime at});

/// The days off of friends in the months before this one, for what a year adds
/// up to. They are asked for when a year is looked at and are not kept on the
/// phone, where the rosters of friends are for what comes.
class PastDaysOff {
  PastDaysOff({required this._api, required this._now});

  /// What is over seldom changes.
  static const _staleAfter = Duration(hours: 12);

  final FriendApi _api;
  final DateTime Function() _now;

  /// By the number of the friend and the year.
  final _told = Rx<Map<(int, int), _Told>>(const {});
  final _asking = <(int, int)>{};

  /// Counts the accounts, as an answer may come for the one before.
  int _account = 0;

  void forget() {
    _account++;
    _asking.clear();
    if (_told.value.isNotEmpty) _told.value = const {};
  }

  DateTime get _thisMonth {
    final today = AppUtils.calendarDay(_now().toUtc().seoulWallTime);
    return DateTime.utc(today.year, today.month);
  }

  /// The first day of [year] that [friend] shows.
  static DateTime _firstDay(Friend friend, int year) {
    final first = DateTime.utc(year);
    return friend.visibleFrom.isAfter(first) ? friend.visibleFrom : first;
  }

  /// The days each friend has off, those of [year] all among them, where
  /// [recent] holds their rosters from this month on. Null while anything of it
  /// has not been asked for: too low a number is worse than none.
  Map<Friend, Set<DateTime>>? of(int year, Map<Friend, SharedRoster> recent) {
    final told = _told.value;
    final thisMonth = _thisMonth;
    final found = <Friend, Set<DateTime>>{};
    for (final MapEntry(key: friend, value: roster) in recent.entries) {
      if (!_firstDay(friend, year).isBefore(thisMonth)) {
        found[friend] = roster.freeDays;
        continue;
      }
      final before = told[(friend.id, year)];
      if (before == null) return null;
      found[friend] = {
        ...before.daysOff,
        for (final day in roster.freeDays)
          if (day.isAfter(before.to)) day,
      };
    }
    return found;
  }

  /// Sees to it that [of] can answer for [year] with each of [friends].
  Future<void> look(int year, Iterable<Friend> friends) async {
    final lastMonth = DutyRoster.dayAfter(_thisMonth, -1);
    final last = DateTime.utc(year, 12, 31);
    final to = lastMonth.isBefore(last) ? lastMonth : last;
    DateTime? from;
    final ids = <int>[];
    for (final friend in friends) {
      final first = _firstDay(friend, year);
      if (first.isAfter(to)) continue;
      final key = (friend.id, year);
      final told = _told.value[key];
      final isFresh =
          told != null &&
          !told.to.isBefore(to) &&
          _now().difference(told.at).abs() < _staleAfter;
      if (isFresh || !_asking.add(key)) continue;
      ids.add(friend.id);
      if (from == null || first.isBefore(from)) from = first;
    }
    if (from == null) return;
    final account = _account;
    final rosters = await _api.readRosters(ids, from: from, to: to);
    if (account != _account) return;
    _asking.removeAll([for (final id in ids) (id, year)]);
    if (rosters == null) return;
    final at = _now();
    _told.value = {
      ..._told.value,
      for (final id in ids)
        (id, year): (
          daysOff: (rosters[id] ?? SharedRoster.empty).freeDays,
          to: to,
          at: at,
        ),
    };
  }
}
