import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:get/get.dart';

/// The room I am in, as its host or as one of those who came. It goes on
/// without a screen for as long as the server keeps it open, so that closing
/// one by accident costs nobody anything.
class FriendRoomVisit {
  FriendRoomVisit({required this._api, required this._onFriends});

  final FriendApi _api;

  /// Everybody in the room is friends now.
  final Future<void> Function() _onFriends;

  final room = Rxn<FriendRoom>();

  bool get isOpen => room.value?.status == FriendRoomStatus.open;

  /// Opens one of my own. The server closes the one I had before.
  Future<RequestResult<FriendRoom>> open(String name, {int? groupId}) =>
      _enter(_api.openRoom(name, groupId: groupId));

  Future<RequestResult<FriendRoom>> join(String token) async {
    final before = room.value;
    final result = await _enter(_api.joinRoom(token));
    // Nobody is to wait for a host who went to another room.
    if (result is RequestSuccess<FriendRoom> &&
        before != null &&
        before.isHosting &&
        before.id != result.data.id) {
      await _goOut(before);
    }
    return result;
  }

  /// Counts the rooms I went to. Only the last one is where I am.
  int _visits = 0;

  Future<RequestResult<FriendRoom>> _enter(
    Future<RequestResult<FriendRoom>> asked,
  ) async {
    final visit = ++_visits;
    final result = await asked;
    if (result is RequestSuccess<FriendRoom> && visit == _visits) {
      _show(result.data);
    }
    return result;
  }

  void _show(FriendRoom next) {
    final wasDone = room.value?.status == FriendRoomStatus.completed;
    room.value = next;
    if (next.status == FriendRoomStatus.completed && !wasDone) _onFriends();
  }

  Future<void>? _looking;

  /// Sees who came in, and whether it is over. Whoever was put out finds the
  /// room gone.
  Future<void> look() =>
      _looking ??= _look().whenComplete(() => _looking = null);

  Future<void> _look() async {
    final before = room.value;
    if (before == null || !isOpen) return;
    final result = await _api.getRoom(before.id);
    // It may have been left, or changed by me, since.
    if (!identical(room.value, before)) return;
    switch (result) {
      case RequestSuccess(:final data):
        _show(data);
      case RequestFail(:final response?)
          when response.statusCode == HttpStatus.notFound:
        room.value = null;
      case RequestFail():
        break;
    }
  }

  /// Makes friends of all who are on the screen. When somebody else came in
  /// just then the server refuses, and the room shows them.
  Future<RequestResult<FriendRoom>> complete() async {
    final current = room.value!;
    final result = await _api.completeRoom(current.id, [
      for (final member in current.members) member.id,
    ]);
    switch (result) {
      case RequestSuccess(:final data):
        _show(data);
      case RequestFail():
        // One under way may be from before.
        await _looking;
        await look();
    }
    return result;
  }

  /// Puts [member] out.
  Future<RequestResult<bool>> remove(FriendRoomMember member) async {
    final before = room.value!;
    final without = before.without(member.id);
    room.value = without;
    final result = await _api.removeFromRoom(before.id, member.id);
    if (result is RequestFail && identical(room.value, without)) {
      room.value = before;
    }
    return result;
  }

  /// Goes out. The host closes the room with that.
  Future<void> leave() async {
    final left = room.value;
    room.value = null;
    if (left != null) await _goOut(left);
  }

  /// Closes a room of mine that nobody came to. One with people in it waits
  /// for me to come back.
  Future<void> leaveEmpty() async {
    final left = room.value;
    if (left == null || !isOpen) return;
    if (!left.isHosting || left.others.isNotEmpty) return;
    room.value = null;
    // Somebody may have come in since the last look.
    final result = await _api.getRoom(left.id);
    if (result case RequestSuccess(:final data)
        when data.others.isNotEmpty && room.value == null) {
      _show(data);
    } else {
      await _goOut(left);
    }
  }

  Future<void> _goOut(FriendRoom left) async {
    final me = left.members.where((member) => member.isMe).firstOrNull;
    if (me == null || left.status != FriendRoomStatus.open) return;
    // Without an answer it is over in ten minutes by itself.
    await _api.removeFromRoom(left.id, me.id);
  }

  /// Forgets the room without a word to the server, once it is over or the
  /// account has changed.
  void leaveBehind() => room.value = null;
}
