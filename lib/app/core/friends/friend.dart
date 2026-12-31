import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:flutter/foundation.dart';

/// What can be shown to a friend, each for itself. One's own appointments are
/// none of them: nobody ever sees those.
enum SharePart {
  duty('duty', '근무'),
  daysOff('daysOff', '쉬는 날'),
  sleep('sleep', '자는 시간'),
  status('status', '지금 상태');

  const SharePart(this.field, this.label);

  /// How the server writes it.
  final String field;
  final String label;
}

/// What one person shows another.
@immutable
class Sharing {
  const Sharing(this.parts);

  factory Sharing.fromValue(Map<String, dynamic> value) => Sharing({
    for (final part in SharePart.values)
      if (value[part.field] as bool) part,
  });

  /// What friends see of each other from the start.
  static const usual = Sharing({SharePart.duty, SharePart.daysOff});

  final Set<SharePart> parts;

  bool shows(SharePart part) => parts.contains(part);

  /// Nothing of the roster itself, whatever is said of the moment.
  bool get hidesRoster => !shows(SharePart.duty) && !shows(SharePart.daysOff);

  Sharing change(SharePart part, {required bool isShown}) =>
      Sharing({...parts.where((other) => other != part), if (isShown) part});

  Map<String, dynamic> toValue() => {
    for (final part in SharePart.values) part.field: shows(part),
  };

  @override
  bool operator ==(Object other) =>
      other is Sharing && setEquals(other.parts, parts);

  @override
  int get hashCode => Object.hashAllUnordered(parts);
}

@immutable
class Friend {
  const Friend({
    required this.id,
    required this.name,
    this.role,
    this.isFavorite = false,
    this.shares = Sharing.usual,
    this.sharesWithMe = Sharing.usual,
    required this.visibleFrom,
    this.status,
  });

  factory Friend.fromValue(Map<String, dynamic> value) => Friend(
    id: value['id'] as int,
    name: value['name'] as String,
    role: DutyRole.values
        .where((role) => role.code == value['role'])
        .firstOrNull,
    isFavorite: value['favorite'] as bool,
    shares: Sharing.fromValue(value['shares'] as Map<String, dynamic>),
    sharesWithMe: Sharing.fromValue(
      value['sharesWithMe'] as Map<String, dynamic>,
    ),
    visibleFrom: ServerValue.day(value['visibleFrom']),
    status: value['status'] as String?,
  );

  /// Stands for this friendship alone: with the same person, a later one has
  /// another.
  final int id;
  final String name;
  final DutyRole? role;
  final bool isFavorite;

  /// What I show them.
  final Sharing shares;
  final Sharing sharesWithMe;

  /// Neither sees anything of the other from before this day.
  final DateTime visibleFrom;

  /// What they were doing when the server was asked, as it writes it. Null
  /// where they do not show it.
  final String? status;

  Friend copyWith({bool? isFavorite, Sharing? shares}) => Friend(
    id: id,
    name: name,
    role: role,
    isFavorite: isFavorite ?? this.isFavorite,
    shares: shares ?? this.shares,
    sharesWithMe: sharesWithMe,
    visibleFrom: visibleFrom,
    status: status,
  );

  /// For keeping on the phone. What they were doing is not worth keeping.
  Map<String, dynamic> toValue() => {
    'id': id,
    'name': name,
    'role': role?.code,
    'favorite': isFavorite,
    'shares': shares.toValue(),
    'sharesWithMe': sharesWithMe.toValue(),
    'visibleFrom': AppUtils.formatIsoDate(visibleFrom),
  };

  @override
  String toString() => 'Friend($id $name)';
}

/// Friends put together under a name only the person who did so sees.
@immutable
class FriendGroup {
  const FriendGroup({
    required this.id,
    required this.name,
    required this.friendIds,
    this.isGathering = false,
    this.startOn,
    this.startDates = const {},
  });

  factory FriendGroup.fromValue(Map<String, dynamic> value) => FriendGroup(
    id: value['id'] as int,
    name: value['name'] as String,
    friendIds: [...(value['friendIds'] as List).cast<int>()],
    isGathering: value['gathering'] as bool,
    startOn: value['startOn'] == null
        ? null
        : ServerValue.day(value['startOn']),
    startDates: {
      for (final date
          in (value['startDates'] as List).cast<Map<String, dynamic>>())
        date['friendId'] as int: ServerValue.day(date['startOn']),
    },
  );

  final int id;
  final String name;
  final List<int> friendIds;

  /// It came of a room, whose people all have it: they can show each other
  /// their first day at work, and call in more.
  final bool isGathering;

  /// My own first day at work, as this gathering sees it.
  final DateTime? startOn;
  final Map<int, DateTime> startDates;

  static const maxNameLength = 12;

  FriendGroup copyWith({List<int>? friendIds, DateTime? Function()? startOn}) =>
      FriendGroup(
        id: id,
        name: name,
        friendIds: friendIds ?? this.friendIds,
        isGathering: isGathering,
        startOn: startOn == null ? this.startOn : startOn(),
        startDates: startDates,
      );

  Map<String, dynamic> toValue() => {
    'id': id,
    'name': name,
    'friendIds': friendIds,
    'gathering': isGathering,
    'startOn': startOn == null ? null : AppUtils.formatIsoDate(startOn!),
    'startDates': [
      for (final MapEntry(key: id, value: day) in startDates.entries)
        {'friendId': id, 'startOn': AppUtils.formatIsoDate(day)},
    ],
  };
}

/// Somebody who wants to be a friend, or is asked to be one.
@immutable
class FriendRequest {
  const FriendRequest({
    required this.id,
    required this.name,
    required this.requestedAt,
  });

  factory FriendRequest.fromValue(Map<String, dynamic> value) => FriendRequest(
    id: value['id'] as int,
    name: value['name'] as String,
    requestedAt: ServerValue.time(value['requestedAt']),
  );

  final int id;
  final String name;
  final DateTime requestedAt;
}

@immutable
class FriendRequests {
  const FriendRequests({this.received = const [], this.sent = const []});

  factory FriendRequests.fromValue(Map<String, dynamic> value) =>
      FriendRequests(
        received: ServerValue.list(value['received'], FriendRequest.fromValue),
        sent: ServerValue.list(value['sent'], FriendRequest.fromValue),
      );

  final List<FriendRequest> received;
  final List<FriendRequest> sent;
}

/// The name friends see.
@immutable
class MyProfile {
  const MyProfile({required this.name, required this.isChosen});

  factory MyProfile.fromValue(Map<String, dynamic> value) => MyProfile(
    name: value['name'] as String,
    isChosen: value['chosen'] as bool,
  );

  final String name;

  /// Whether the person picked it. Until then it is the account's nickname.
  final bool isChosen;

  static const maxNameLength = 20;
}

/// A way to become friends that is passed on: as a code to scan, or a link.
enum FriendLinkKind {
  qr('QR'),
  one('ONE'),
  many('MANY'),

  /// Shows somebody without the app the days off alone.
  daysOffOne('DAYS_OFF_ONE'),
  daysOffMany('DAYS_OFF_MANY');

  const FriendLinkKind(this.code);

  final String code;

  static FriendLinkKind fromCode(Object? code) =>
      values.firstWhere((kind) => kind.code == code);
}

@immutable
class FriendLink {
  const FriendLink({
    required this.id,
    required this.kind,
    required this.url,
    required this.instantUntil,
    required this.expiresAt,
  });

  factory FriendLink.fromValue(Map<String, dynamic> value) => FriendLink(
    id: value['id'] as int,
    kind: FriendLinkKind.fromCode(value['kind']),
    url: value['url'] as String,
    instantUntil: ServerValue.time(value['instantUntil']),
    expiresAt: ServerValue.time(value['expiresAt']),
  );

  final int id;
  final FriendLinkKind kind;
  final String url;

  /// What makes [url] this one.
  String get token => Uri.parse(url).pathSegments.last;

  /// Whoever uses it until then is a friend at once. Later the one who made
  /// it is asked first.
  final DateTime instantUntil;
  final DateTime expiresAt;
}

/// What somebody who opened a link is shown before they say yes: who it is
/// from, and none of their duties.
@immutable
class FriendLinkPreview {
  const FriendLinkPreview({
    required this.ownerName,
    required this.isInstant,
    required this.isMine,
  });

  factory FriendLinkPreview.fromValue(Map<String, dynamic> value) =>
      FriendLinkPreview(
        ownerName: value['ownerName'] as String,
        isInstant: value['instant'] as bool,
        isMine: value['mine'] as bool,
      );

  final String ownerName;
  final bool isInstant;
  final bool isMine;
}

enum FriendRoomStatus {
  open('OPEN'),

  /// Everybody in it is friends now.
  completed('COMPLETED'),
  closed('CLOSED');

  const FriendRoomStatus(this.code);

  final String code;

  static FriendRoomStatus fromCode(Object? code) =>
      values.firstWhere((status) => status.code == code);
}

@immutable
class FriendRoomMember {
  const FriendRoomMember({
    required this.id,
    required this.name,
    required this.isHost,
    required this.isMe,
  });

  factory FriendRoomMember.fromValue(Map<String, dynamic> value) =>
      FriendRoomMember(
        id: value['id'] as int,
        name: value['name'] as String,
        isHost: value['host'] as bool,
        isMe: value['me'] as bool,
      );

  final int id;
  final String name;
  final bool isHost;
  final bool isMe;
}

/// Several people in one place becoming friends at once, by a number somebody
/// calls out.
@immutable
class FriendRoom {
  const FriendRoom({
    required this.id,
    required this.name,
    required this.status,
    required this.code,
    required this.url,
    required this.expiresAt,
    required this.isHosting,
    required this.members,
    this.groupId,
  });

  factory FriendRoom.fromValue(Map<String, dynamic> value) => FriendRoom(
    id: value['id'] as int,
    name: value['name'] as String,
    status: FriendRoomStatus.fromCode(value['status']),
    code: value['code'] as String,
    url: value['url'] as String,
    expiresAt: ServerValue.time(value['expiresAt']),
    isHosting: value['hosting'] as bool,
    members: ServerValue.list(value['members'], FriendRoomMember.fromValue),
    groupId: value['groupId'] as int?,
  );

  final int id;
  final String name;
  final FriendRoomStatus status;

  /// Four digits.
  final String code;
  final String url;
  final DateTime expiresAt;
  final bool isHosting;

  /// The host first, then as they came in.
  final List<FriendRoomMember> members;

  /// The group I got of it, once everybody is friends.
  final int? groupId;

  List<FriendRoomMember> get others => [
    for (final member in members)
      if (!member.isMe) member,
  ];

  FriendRoomMember? get host =>
      members.where((member) => member.isHost).firstOrNull;

  FriendRoom without(int memberId) => FriendRoom(
    id: id,
    name: name,
    status: status,
    code: code,
    url: url,
    expiresAt: expiresAt,
    isHosting: isHosting,
    members: [
      for (final member in members)
        if (member.id != memberId) member,
    ],
    groupId: groupId,
  );
}

/// A room as it looks before going in.
@immutable
class FriendRoomPreview {
  const FriendRoomPreview({
    required this.token,
    required this.name,
    required this.hostName,
    required this.memberNames,
    required this.memberCount,
    required this.isJoined,
    required this.expiresAt,
  });

  factory FriendRoomPreview.fromValue(Map<String, dynamic> value) =>
      FriendRoomPreview(
        token: value['token'] as String,
        name: value['name'] as String,
        hostName: value['hostName'] as String,
        memberNames: [...(value['memberNames'] as List).cast<String>()],
        memberCount: value['memberCount'] as int,
        isJoined: value['joined'] as bool,
        expiresAt: ServerValue.time(value['expiresAt']),
      );

  final String token;
  final String name;
  final String hostName;
  final List<String> memberNames;
  final int memberCount;
  final bool isJoined;
  final DateTime expiresAt;
}

/// Whether somebody who was asked can come. Null while they have not said.
bool? _answer(Object? code) => switch (code) {
  null => null,
  'YES' => true,
  'NO' => false,
  _ => throw FormatException('Unknown answer', code),
};

String? _answerCode(bool? answer) => switch (answer) {
  null => null,
  true => 'YES',
  false => 'NO',
};

@immutable
class MeetupGuest {
  const MeetupGuest({required this.friendId, required this.name, this.comes});

  factory MeetupGuest.fromValue(Map<String, dynamic> value) => MeetupGuest(
    friendId: value['friendId'] as int,
    name: value['name'] as String,
    comes: _answer(value['answer']),
  );

  final int friendId;
  final String name;

  /// Null until they answer.
  final bool? comes;

  Map<String, dynamic> toValue() => {
    'friendId': friendId,
    'name': name,
    'answer': _answerCode(comes),
  };
}

/// A day I asked friends about, or put down with them. One a day.
@immutable
class Meetup {
  const Meetup({
    required this.day,
    required this.isSettled,
    this.freeFrom,
    this.freeUntil,
    required this.guests,
  });

  factory Meetup.fromValue(Map<String, dynamic> value) => Meetup(
    day: ServerValue.day(value['date']),
    isSettled: value['settled'] as bool,
    freeFrom: value['freeFromMinute'] as int?,
    freeUntil: value['freeUntilMinute'] as int?,
    guests: ServerValue.list(value['guests'], MeetupGuest.fromValue),
  );

  final DateTime day;

  /// We are meeting, rather than asking whether to.
  final bool isSettled;

  /// The minutes I am free between. Null for the morning, and for as long as
  /// the evening goes.
  final int? freeFrom;
  final int? freeUntil;
  final List<MeetupGuest> guests;

  Map<String, dynamic> toValue() => {
    'date': AppUtils.formatIsoDate(day),
    'settled': isSettled,
    'freeFromMinute': freeFrom,
    'freeUntilMinute': freeUntil,
    'guests': [for (final guest in guests) guest.toValue()],
  };
}

/// A day a friend asked me about, or put down with me.
@immutable
class Invitation {
  const Invitation({
    required this.id,
    required this.day,
    required this.isSettled,
    this.freeFrom,
    this.freeUntil,
    required this.friendId,
    required this.name,
    this.comes,
  });

  factory Invitation.fromValue(Map<String, dynamic> value) => Invitation(
    id: value['id'] as int,
    day: ServerValue.day(value['date']),
    isSettled: value['settled'] as bool,
    freeFrom: value['freeFromMinute'] as int?,
    freeUntil: value['freeUntilMinute'] as int?,
    friendId: value['friendId'] as int,
    name: value['name'] as String,
    comes: _answer(value['answer']),
  );

  final int id;
  final DateTime day;
  final bool isSettled;
  final int? freeFrom;
  final int? freeUntil;
  final int friendId;
  final String name;

  /// What I answered.
  final bool? comes;

  Invitation answered({required bool comes}) => Invitation(
    id: id,
    day: day,
    isSettled: isSettled,
    freeFrom: freeFrom,
    freeUntil: freeUntil,
    friendId: friendId,
    name: name,
    comes: comes,
  );

  Map<String, dynamic> toValue() => {
    'id': id,
    'date': AppUtils.formatIsoDate(day),
    'settled': isSettled,
    'freeFromMinute': freeFrom,
    'freeUntilMinute': freeUntil,
    'friendId': friendId,
    'name': name,
    'answer': _answerCode(comes),
  };
}

/// The days I meet friends on, from today.
@immutable
class Meetups {
  const Meetups({this.hosting = const [], this.invited = const []});

  factory Meetups.fromValue(Map<String, dynamic> value) => Meetups(
    hosting: ServerValue.list(value['hosting'], Meetup.fromValue),
    invited: ServerValue.list(value['invited'], Invitation.fromValue),
  );

  final List<Meetup> hosting;
  final List<Invitation> invited;

  Meetup? on(DateTime day) =>
      hosting.where((meetup) => meetup.day == day).firstOrNull;

  /// Those whose hosts wait to hear whether I can come.
  List<Invitation> get unanswered => [
    for (final invitation in invited)
      if (invitation.comes == null && !invitation.isSettled) invitation,
  ];

  Map<String, dynamic> toValue() => {
    'hosting': [for (final meetup in hosting) meetup.toValue()],
    'invited': [for (final invitation in invited) invitation.toValue()],
  };
}

@immutable
class BlockedPerson {
  const BlockedPerson({
    required this.id,
    required this.name,
    required this.blockedAt,
  });

  factory BlockedPerson.fromValue(Map<String, dynamic> value) => BlockedPerson(
    id: value['id'] as int,
    name: value['name'] as String,
    blockedAt: ServerValue.time(value['blockedAt']),
  );

  final int id;
  final String name;
  final DateTime blockedAt;
}

enum ReportReason {
  profile('OFFENSIVE_PROFILE', '불쾌한 이름이에요'),
  harassment('HARASSMENT', '괴롭히는 말을 보내요'),
  impersonation('IMPERSONATION', '다른 사람인 척해요');

  const ReportReason(this.code, this.label);

  final String code;
  final String label;
}

/// My roster for whoever has the address, without the app.
@immutable
class DutyLink {
  const DutyLink({this.url, this.hidesPast = true, this.showsSleep = true});

  factory DutyLink.fromValue(Map<String, dynamic> value) => DutyLink(
    url: value['url'] as String?,
    hidesPast: value['hidesPast'] as bool,
    showsSleep: value['showsSleep'] as bool,
  );

  /// Null while nothing is open.
  final String? url;
  final bool hidesPast;
  final bool showsSleep;
}
