import 'package:flutter/foundation.dart';

DateTime? _instant(Object? millis) => millis == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(millis as int, isUtc: true);

/// Somebody to get up with, or to be woken by: a friend, a person of the
/// ward, or both at once. The server goes by one of the two numbers.
@immutable
class WakePerson {
  const WakePerson({this.friendId, this.memberId});

  factory WakePerson.fromValue(Map<String, dynamic> value) => WakePerson(
    friendId: value['friendId'] as int?,
    memberId: value['wardMemberId'] as int?,
  );

  final int? friendId;
  final int? memberId;

  /// Whoever is both is still a friend when one of them moves to another ward.
  Map<String, Object?> toValue() =>
      friendId == null ? {'wardMemberId': memberId} : {'friendId': friendId};

  bool isSameAs(WakePerson other) =>
      (friendId != null && other.friendId == friendId) ||
      (memberId != null && other.memberId == memberId);

  @override
  bool operator ==(Object other) =>
      other is WakePerson &&
      other.friendId == friendId &&
      other.memberId == memberId;

  @override
  int get hashCode => Object.hash(friendId, memberId);
}

enum WakeHelperState {
  /// They have not answered. Nobody is told that somebody said no.
  waiting,
  accepted,

  /// They would, and cannot be told: their notices are off, or they are
  /// signed in nowhere.
  unreachable;

  static WakeHelperState fromCode(Object? code) => switch (code) {
    'ACCEPTED' => accepted,
    'UNREACHABLE' => unreachable,
    _ => waiting,
  };
}

/// Who is asked to call when an alarm stays without an answer.
@immutable
class WakeHelper {
  const WakeHelper({
    required this.name,
    required this.person,
    required this.state,
  });

  factory WakeHelper.fromValue(Map<String, dynamic> value) => WakeHelper(
    name: value['name'] as String,
    person: WakePerson.fromValue(value),
    state: WakeHelperState.fromCode(value['state']),
  );

  final String name;
  final WakePerson person;
  final WakeHelperState state;
}

/// Somebody who asks this account to call them when they do not get up.
@immutable
class WakeRequest {
  const WakeRequest({
    required this.id,
    required this.name,
    required this.isAccepted,
    this.alertedAt,
    this.awakeAt,
  });

  factory WakeRequest.fromValue(Map<String, dynamic> value) {
    final alert = value['lastAlert'] as Map<String, dynamic>?;
    return WakeRequest(
      id: value['id'] as int,
      name: value['name'] as String,
      isAccepted: value['accepted'] as bool,
      alertedAt: _instant(alert?['alertedAt']),
      awakeAt: _instant(alert?['awakeAt']),
    );
  }

  final int id;
  final String name;
  final bool isAccepted;

  /// When the account was last told that there is no answer, within the last
  /// twelve hours, and when they did get up after that.
  final DateTime? alertedAt;
  final DateTime? awakeAt;

  /// Whether somebody should call them right now.
  bool get isUrgent => alertedAt != null && awakeAt == null;

  WakeRequest accepted() => WakeRequest(id: id, name: name, isAccepted: true);
}

enum WakeMateState {
  beforeAlarm,
  noAnswer,
  awake;

  static WakeMateState fromCode(Object? code) => switch (code) {
    'AWAKE' => awake,
    'NO_ANSWER' => noAnswer,
    _ => beforeAlarm,
  };
}

/// Somebody who gets up for the same duty this morning.
@immutable
class WakeMate {
  const WakeMate({
    required this.name,
    required this.person,
    required this.state,
    this.awakeAt,
    this.canNudge = false,
  });

  factory WakeMate.fromValue(Map<String, dynamic> value) => WakeMate(
    name: value['name'] as String,
    person: WakePerson.fromValue(value),
    state: WakeMateState.fromCode(value['state']),
    awakeAt: _instant(value['awakeAt']),
    canNudge: value['canNudge'] as bool,
  );

  final String name;
  final WakePerson person;
  final WakeMateState state;
  final DateTime? awakeAt;

  /// Whether their phone can be made to ring once more.
  final bool canNudge;
}
