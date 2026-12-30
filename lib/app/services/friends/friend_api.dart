import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/server_answer.dart';
import 'package:duty_it/app/services/friends/ward_api.dart';

/// The server's side of friends: who they are, what they show, and meeting
/// them.
class FriendApi {
  const FriendApi(this._client);

  final ApiClient _client;

  WardApi get ward => WardApi(_client);

  /// How many friends, each by the days asked for, one answer holds.
  static const maxFriendDays = 36600;

  // ---------- Friends ----------

  Future<RequestResult<List<Friend>>> getFriends() => _client.ask(
    'GET',
    '/v1/friends',
    read: ServerAnswer.many(Friend.fromValue),
  );

  /// Changes what is given for all of [ids], and leaves the rest as it is.
  Future<RequestResult<bool>> updateFriends(
    Iterable<int> ids, {
    bool? isFavorite,
    Map<SharePart, bool>? shares,
  }) => _client.ask(
    'PATCH',
    '/v1/friends',
    body: {
      'friendIds': ids.toList(),
      'favorite': ?isFavorite,
      if (shares != null)
        'shares': {
          for (final MapEntry(key: part, value: isShown) in shares.entries)
            part.field: isShown,
        },
    },
    read: ServerAnswer.none,
  );

  Future<RequestResult<bool>> endFriendship(int id) =>
      _client.drop('/v1/friends/$id');

  /// What friends show from [from] to [to], both included: all of them, or
  /// those with [ids]. The server answers for [maxFriendDays] at once.
  Future<RequestResult<Map<int, SharedRoster>>> getRosters({
    Iterable<int>? ids,
    required DateTime from,
    required DateTime to,
  }) => _client.ask(
    'GET',
    '/v1/friends/duties',
    query: {
      'from': AppUtils.formatIsoDate(from),
      'to': AppUtils.formatIsoDate(to),
      'friendIds': ?ids?.join(','),
    },
    read: (answer) => {
      for (final item in (answer as List).cast<Map<String, dynamic>>())
        item['friendId'] as int: SharedRoster.fromValue(item),
    },
  );

  /// The same for all of [ids], in as many questions as that takes, or null
  /// when one of them was not answered. [isEverybody] saves naming them.
  Future<Map<int, SharedRoster>?> readRosters(
    List<int> ids, {
    required DateTime from,
    required DateTime to,
    bool isEverybody = false,
  }) async {
    final days = to.difference(from).inDays + 1;
    // Their numbers have to fit into one address as well.
    final atOnce = (maxFriendDays ~/ days).clamp(1, 400);
    final answers = await Future.wait([
      for (var i = 0; i < ids.length; i += atOnce)
        getRosters(
          ids: isEverybody && ids.length <= atOnce
              ? null
              : ids.sublist(i, (i + atOnce).clamp(0, ids.length)),
          from: from,
          to: to,
        ),
    ]);
    final found = <int, SharedRoster>{};
    for (final answer in answers) {
      if (answer is! RequestSuccess<Map<int, SharedRoster>>) return null;
      found.addAll(answer.data);
    }
    return found;
  }

  // ---------- Groups ----------

  Future<RequestResult<List<FriendGroup>>> getGroups() => _client.ask(
    'GET',
    '/v1/friend-groups',
    read: ServerAnswer.many(FriendGroup.fromValue),
  );

  /// Makes a group, or replaces the one with [id].
  Future<RequestResult<FriendGroup>> saveGroup({
    int? id,
    required String name,
    required Iterable<int> friendIds,
  }) => _client.ask(
    id == null ? 'POST' : 'PUT',
    id == null ? '/v1/friend-groups' : '/v1/friend-groups/$id',
    body: {'name': name, 'friendIds': friendIds.toList()},
    read: ServerAnswer.one(FriendGroup.fromValue),
  );

  Future<RequestResult<bool>> deleteGroup(int id) =>
      _client.drop('/v1/friend-groups/$id');

  Future<RequestResult<bool>> saveStartDate(int groupId, DateTime? day) =>
      _client.ask(
        'PUT',
        '/v1/friend-groups/$groupId/start-date',
        body: {'startOn': day == null ? null : AppUtils.formatIsoDate(day)},
        read: ServerAnswer.none,
      );

  // ---------- Becoming friends ----------

  static int? _friendId(Object? answer) =>
      (answer as Map<String, dynamic>)['friendId'] as int?;

  Future<RequestResult<FriendRequests>> getRequests() => _client.ask(
    'GET',
    '/v1/friend-requests',
    read: ServerAnswer.one(FriendRequests.fromValue),
  );

  /// Who that makes a friend, by their number as one.
  Future<RequestResult<int?>> acceptRequest(int id) =>
      _client.ask('POST', '/v1/friend-requests/$id/accept', read: _friendId);

  /// Turns a request down, or takes back one's own. Nobody hears of it.
  Future<RequestResult<bool>> dropRequest(int id) =>
      _client.drop('/v1/friend-requests/$id');

  Future<RequestResult<FriendLink>> createLink(FriendLinkKind kind) =>
      _client.ask(
        'POST',
        '/v1/friend-links',
        body: {'kind': kind.code},
        read: ServerAnswer.one(FriendLink.fromValue),
      );

  Future<RequestResult<bool>> closeLink(int id) =>
      _client.drop('/v1/friend-links/$id');

  Future<RequestResult<FriendLinkPreview>> openLink(String token) =>
      _client.ask(
        'GET',
        '/v1/friend-links/open/${Uri.encodeComponent(token)}',
        read: ServerAnswer.one(FriendLinkPreview.fromValue),
      );

  /// Null while the one who made the link still has to say yes.
  Future<RequestResult<int?>> acceptLink(String token) => _client.ask(
    'POST',
    '/v1/friend-links/open/${Uri.encodeComponent(token)}/accept',
    read: _friendId,
  );

  // ---------- Rooms ----------

  /// Opens a room. The people who come join the gathering of [groupId].
  Future<RequestResult<FriendRoom>> openRoom(String name, {int? groupId}) =>
      _client.ask(
        'POST',
        '/v1/friend-rooms',
        body: {'name': name, 'groupId': groupId},
        read: ServerAnswer.one(FriendRoom.fromValue),
      );

  Future<RequestResult<FriendRoom>> getRoom(int id) => _client.ask(
    'GET',
    '/v1/friend-rooms/$id',
    read: ServerAnswer.one(FriendRoom.fromValue),
  );

  Future<RequestResult<FriendRoomPreview>> findRoom(String code) => _client.ask(
    'POST',
    '/v1/friend-rooms/find',
    body: {'code': code},
    read: ServerAnswer.one(FriendRoomPreview.fromValue),
  );

  Future<RequestResult<FriendRoomPreview>> openRoomLink(String token) =>
      _client.ask(
        'GET',
        '/v1/friend-rooms/open/${Uri.encodeComponent(token)}',
        read: ServerAnswer.one(FriendRoomPreview.fromValue),
      );

  Future<RequestResult<FriendRoom>> joinRoom(String token) => _client.ask(
    'POST',
    '/v1/friend-rooms/open/${Uri.encodeComponent(token)}/join',
    read: ServerAnswer.one(FriendRoom.fromValue),
  );

  /// Leaves the room, or puts somebody out of one's own.
  Future<RequestResult<bool>> removeFromRoom(int roomId, int memberId) =>
      _client.drop('/v1/friend-rooms/$roomId/members/$memberId');

  /// Makes everybody friends. [memberIds] are all who were on the screen: the
  /// server refuses when somebody else came in meanwhile.
  Future<RequestResult<FriendRoom>> completeRoom(
    int id,
    Iterable<int> memberIds,
  ) => _client.ask(
    'POST',
    '/v1/friend-rooms/$id/complete',
    body: {'memberIds': memberIds.toList()},
    read: ServerAnswer.one(FriendRoom.fromValue),
  );

  // ---------- Meeting ----------

  Future<RequestResult<Meetups>> getMeetups() => _client.ask(
    'GET',
    '/v1/meetups',
    read: ServerAnswer.one(Meetups.fromValue),
  );

  /// Asks friends about a day or puts it down with them, as [meetup] says.
  /// Sent again it changes nothing.
  Future<RequestResult<Meetup>> saveMeetup(Meetup meetup) => _client.ask(
    'PUT',
    '/v1/meetups/${AppUtils.formatIsoDate(meetup.day)}',
    body: {
      'friendIds': [for (final guest in meetup.guests) guest.friendId],
      'settled': meetup.isSettled,
      'freeFromMinute': meetup.freeFrom,
      'freeUntilMinute': meetup.freeUntil,
    },
    read: ServerAnswer.one(Meetup.fromValue),
  );

  Future<RequestResult<bool>> cancelMeetup(DateTime day) =>
      _client.drop('/v1/meetups/${AppUtils.formatIsoDate(day)}');

  Future<RequestResult<bool>> answerInvitation(int id, {required bool comes}) =>
      _client.ask(
        'PUT',
        '/v1/meetups/invitations/$id/answer',
        body: {'answer': comes ? 'YES' : 'NO'},
        read: ServerAnswer.none,
      );

  // ---------- Oneself, and people to stay away from ----------

  Future<RequestResult<MyProfile>> getMyProfile() => _client.ask(
    'GET',
    '/v1/my-profile',
    read: ServerAnswer.one(MyProfile.fromValue),
  );

  Future<RequestResult<MyProfile>> saveMyName(String name) => _client.ask(
    'PUT',
    '/v1/my-profile',
    body: {'name': name},
    read: ServerAnswer.one(MyProfile.fromValue),
  );

  Future<RequestResult<List<BlockedPerson>>> getBlocked() => _client.ask(
    'GET',
    '/v1/user-blocks',
    read: ServerAnswer.many(BlockedPerson.fromValue),
  );

  static Map<String, dynamic> _person(int? friendId, int? requestId) => {
    'friendId': friendId,
    'friendRequestId': requestId,
  };

  Future<RequestResult<bool>> block({int? friendId, int? requestId}) =>
      _client.ask(
        'POST',
        '/v1/user-blocks',
        body: _person(friendId, requestId),
        read: ServerAnswer.none,
      );

  Future<RequestResult<bool>> unblock(int id) =>
      _client.drop('/v1/user-blocks/$id');

  /// Tells the people behind the app, and blocks the person as well.
  Future<RequestResult<bool>> report(
    ReportReason reason, {
    int? friendId,
    int? requestId,
  }) => _client.ask(
    'POST',
    '/v1/user-reports',
    body: {'person': _person(friendId, requestId), 'reason': reason.code},
    read: ServerAnswer.none,
  );

  // ---------- The roster without the app ----------

  Future<RequestResult<DutyLink>> getDutyLink() => _client.ask(
    'GET',
    '/v1/duty-link',
    read: ServerAnswer.one(DutyLink.fromValue),
  );

  Future<RequestResult<DutyLink>> openDutyLink({
    required bool hidesPast,
    required bool showsSleep,
  }) => _client.ask(
    'PUT',
    '/v1/duty-link',
    body: {'hidesPast': hidesPast, 'showsSleep': showsSleep},
    read: ServerAnswer.one(DutyLink.fromValue),
  );

  Future<RequestResult<bool>> closeDutyLink() => _client.drop('/v1/duty-link');
}
