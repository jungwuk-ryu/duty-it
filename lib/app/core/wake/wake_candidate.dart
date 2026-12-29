import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:flutter/foundation.dart';

/// How somebody's own day goes with the morning in question, the best first.
enum WakeFit {
  /// They get up for the same duty.
  sameDuty,

  /// They are at work through the night.
  atWork,
  dayOff,
  unknown,
}

/// Somebody who could be asked to call when an alarm stays without an answer.
@immutable
class WakeCandidate {
  const WakeCandidate({
    required this.name,
    required this.person,
    required this.fit,
    this.note,
  });

  final String name;
  final WakePerson person;
  final WakeFit fit;

  /// Why them, as far as their roster tells, or else where they are known
  /// from. Nobody is said to be awake who may be asleep.
  final String? note;

  /// Two duties that start so close together have people up at about the same
  /// time.
  static const _close = 60;

  /// Everybody there is to ask, those first who are the most likely to be up
  /// when [alarm] rings. Without one it goes by who they are.
  static List<WakeCandidate> among({
    required DateTime today,
    WakeAlarm? alarm,
    List<Friend> friends = const [],
    Map<int, SharedRoster> rosters = const {},
    List<FriendGroup> groups = const [],
    Ward? ward,
    Iterable<WardPerson> wardPeople = const [],
  }) {
    final members = {
      for (final member in ward?.others ?? const <WardMember>[])
        member.friendId: member,
    };
    final wardRosters = {
      for (final person in wardPeople)
        if (person.memberId case final id?) id: person.roster,
    };
    final date = switch (alarm?.day) {
      null => '',
      final day when day.month == today.month => '${day.day}일',
      final day => DutyWords.date(day),
    };

    WakeCandidate candidate(Friend? friend, WardMember? member) {
      final own = rosters[friend?.id];
      final inWard = wardRosters[member?.id];
      final (fit, reason) = alarm == null
          ? (WakeFit.unknown, null)
          : _fitOf(alarm, date, (day) => own?.on(day) ?? inWard?.on(day));
      final group = friend == null
          ? null
          : groups
                .where((group) => group.friendIds.contains(friend.id))
                .firstOrNull;
      final from = member == null ? group?.name : ward!.name;
      return WakeCandidate(
        name: friend?.name ?? member!.name,
        person: WakePerson(friendId: friend?.id, memberId: member?.id),
        fit: fit,
        note: switch (reason) {
          null => from,
          // A friend needs no introduction.
          final reason when friend == null => '$from · $reason',
          final reason => reason,
        },
      );
    }

    final all = [
      for (final friend in friends) candidate(friend, members[friend.id]),
      for (final member in ward?.others ?? const <WardMember>[])
        if (friends.every((friend) => friend.id != member.friendId))
          candidate(null, member),
    ];
    return [
      // Whoever goes to the same place at the same time comes first of all.
      for (final it in all)
        if (it.fit == WakeFit.sameDuty && it.person.memberId != null) it,
      for (final it in all)
        if (it.fit == WakeFit.sameDuty && it.person.memberId == null) it,
      for (final fit in WakeFit.values.skip(1))
        for (final it in all)
          if (it.fit == fit) it,
    ];
  }

  static (WakeFit, String?) _fitOf(
    WakeAlarm alarm,
    String date,
    SharedDay? Function(DateTime day) on,
  ) {
    final mine = alarm.shift.type;
    final today = on(alarm.day);
    final theirs = today?.type;
    if (theirs != null &&
        theirs.isShift &&
        theirs.kind == mine.kind &&
        theirs.hasTimes &&
        mine.hasTimes &&
        (theirs.startMinute! - mine.startMinute!).abs() <= _close) {
      final being = KoreanParticle.being(mine.name);
      return (WakeFit.sameDuty, '$date 같은 ${mine.name}$being 비슷한 시간에 일어나요');
    }
    final before = DutyRoster.dayAfter(alarm.day, -1);
    if (on(before)?.type case final night?
        when night.isNight && night.hasTimes) {
      final shift = DutyShift.timed(before, night);
      if (shift.isOnAt(alarm.ringsAt)) {
        final being = KoreanParticle.being(night.name);
        final until = DutyWords.clockOf(shift.end);
        return (WakeFit.atWork, '$date $until까지 ${night.name}$being 깨 있어요');
      }
    }
    // Which half of the day a leave takes is not known.
    if (today != null && today.type.isOff && !today.isPartial) {
      return (WakeFit.dayOff, '$date 쉬는 날이에요');
    }
    return (WakeFit.unknown, null);
  }
}
