import 'package:flutter/foundation.dart';

DateTime? _instant(Object? millis) => millis == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(millis as int, isUtc: true);

/// A number to call somebody at, from the contacts of this phone or typed. The
/// server never hears of it.
@immutable
class WakeContact {
  const WakeContact({required this.number, this.name});

  /// As the contacts have them, which may be another name than in the app.
  final String? name;
  final String number;

  @override
  bool operator ==(Object other) =>
      other is WakeContact && other.name == name && other.number == number;

  @override
  int get hashCode => Object.hash(name, number);
}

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
  waiting('WAITING'),
  accepted('ACCEPTED'),

  /// They would, and cannot be told: their notices are off, or they are
  /// signed in nowhere.
  unreachable('UNREACHABLE');

  const WakeHelperState(this.code);

  /// How the server writes it.
  final String code;

  static WakeHelperState fromCode(Object? code) =>
      values.firstWhere((state) => state.code == code, orElse: () => waiting);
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

  /// The way the server tells of them, for keeping on the phone.
  Map<String, Object?> toValue() => {
    'name': name,
    'friendId': person.friendId,
    'wardMemberId': person.memberId,
    'state': state.code,
  };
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

  /// As long as the server lets others make a phone ring once more. A call
  /// later than that wakes nobody for that duty.
  static const _urgentFor = Duration(hours: 3);

  /// Whether somebody should call them at [now].
  bool isUrgentAt(DateTime now) =>
      awakeAt == null &&
      alertedAt != null &&
      now.difference(alertedAt!) < _urgentFor;

  WakeRequest accepted() => WakeRequest(id: id, name: name, isAccepted: true);

  /// The same with no answer until [at], unless something newer is known.
  WakeRequest alerted(DateTime at) =>
      !isAccepted || (alertedAt?.isBefore(at) == false)
      ? this
      : WakeRequest(id: id, name: name, isAccepted: true, alertedAt: at);

  /// The way the server tells of it, for keeping on the phone.
  Map<String, Object?> toValue() => {
    'id': id,
    'name': name,
    'accepted': isAccepted,
    'lastAlert': alertedAt == null
        ? null
        : {
            'alertedAt': alertedAt!.millisecondsSinceEpoch,
            'awakeAt': awakeAt?.millisecondsSinceEpoch,
          },
  };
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
