import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/server_line.dart';

/// Every address the way it goes over the line, against a server that answers
/// as the real one does.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late FakeFriendServer server;
  late FakePerson me, seoyeon, jiu;
  late List<String> strangers;

  Future<FriendApi> signIn(FakePerson? person) async =>
      FriendApi(await dial(server, person, strangers));

  setUp(() {
    strangers = [];
    server = FakeFriendServer(now: () => dutyTime('2026-12-08 12:00'));
    me = server.add('나', hasChosen: false);
    seoyeon = server.add('서연')..works('2026-12-07', 'N O D');
    jiu = server.add('지우');
  });

  test('friends, groups and their rosters', () async {
    final id = server.connect(me, seoyeon);
    final api = await signIn(me);
    expect(dataOf(await api.getFriends()).single.name, '서연');
    expect(
      dataOf(
        await api.updateFriends(
          [id],
          isFavorite: true,
          shares: {SharePart.sleep: true},
        ),
      ),
      isTrue,
    );
    final friend = dataOf(await api.getFriends()).single;
    expect(friend.isFavorite, isTrue);
    expect(friend.shares.parts, {
      SharePart.duty,
      SharePart.daysOff,
      SharePart.sleep,
    });
    final rosters = dataOf(
      await api.getRosters(
        ids: [id],
        from: dutyDate('2026-12-01'),
        to: dutyDate('2026-12-31'),
      ),
    );
    expect(rosters[id]!.days, hasLength(3));

    final group = dataOf(await api.saveGroup(name: '스터디', friendIds: [id]));
    final renamed = await api.saveGroup(
      id: group.id,
      name: '여행',
      friendIds: [],
    );
    expect(dataOf(renamed).friendIds, isEmpty);
    expect(dataOf(await api.getGroups()).single.name, '여행');
    expect(
      statusOf(await api.saveStartDate(group.id, dutyDate('2027-03-02'))),
      409,
      reason: 'only for those who met in a room',
    );
    expect(dataOf(await api.deleteGroup(group.id)), isTrue);
    expect(dataOf(await api.deleteGroup(group.id)), isTrue);
    expect(dataOf(await api.endFriendship(id)), isTrue);
    expect(dataOf(await api.getFriends()), isEmpty);
    expect(strangers, isEmpty);
  });

  test('links and requests', () async {
    final api = await signIn(me);
    final link = dataOf(await api.createLink(FriendLinkKind.many));
    expect(link.url, startsWith('https://www.dutyit.net/f/'));
    final mine = link.url.split('/').last;
    final preview = dataOf(await api.openLink(mine));
    expect((preview.ownerName, preview.isMine), ('나', true));
    expect(preview.isInstant, isFalse);
    expect(statusOf(await api.acceptLink(mine)), 400);

    // 지우 opens it, and I am asked.
    server.answer(jiu.id, 'POST', '/v1/friend-links/open/$mine/accept');
    final request = dataOf(await api.getRequests()).received.single;
    expect(request.name, '지우');
    expect(dataOf(await api.acceptRequest(request.id)), isNotNull);
    expect(statusOf(await api.acceptRequest(request.id)), 404);
    expect(dataOf(await api.closeLink(link.id)), isTrue);
    expect(statusOf(await api.openLink(mine)), 404);

    // One of theirs, which makes friends at once.
    final (_, theirs) = server.answer(
      seoyeon.id,
      'POST',
      '/v1/friend-links',
      body: {'kind': 'ONE'},
    );
    final token = FriendLink.fromValue(theirs! as Map<String, dynamic>).url
        .split('/')
        .last;
    final shown = dataOf(await api.openLink(token));
    expect((shown.ownerName, shown.isInstant), ('서연', true));
    expect(dataOf(await api.acceptLink(token)), isNotNull);
    expect(server.areFriends(me, seoyeon), isTrue);
    expect(strangers, isEmpty);
  });

  test('every kind of invitation opens and leads to a friend', () async {
    final api = await signIn(me);
    for (final (kind, isInstant) in [
      ('QR', true),
      ('ONE', true),
      ('MANY', false),
    ]) {
      final host = server.add('초대 $kind');
      final (_, link) = server.answer(
        host.id,
        'POST',
        '/v1/friend-links',
        body: {'kind': kind},
      );
      final url = (link! as Map<String, dynamic>)['url'] as String;
      final token = url.split('/').last;
      final preview = dataOf(await api.openLink(token));
      expect(preview.ownerName, host.name);
      expect(preview.isInstant, isInstant, reason: kind);
      final friend = dataOf(await api.acceptLink(token));
      expect(friend != null, isInstant, reason: kind);
      expect(server.areFriends(me, host), isInstant, reason: kind);
    }
  });

  test('an invitation needs no duties, and takes none', () {
    const answer = {
      'ownerName': '서연',
      'kind': 'ONE',
      'instant': true,
      'mine': false,
    };
    for (final value in [
      answer,
      // As the server gave it before.
      {
        ...answer,
        'duties': [
          {'type': <String, Object>{}, 'dates': <String>[]},
        ],
      },
    ]) {
      final preview = FriendLinkPreview.fromValue(value);
      expect(preview.ownerName, '서연');
      expect((preview.isInstant, preview.isMine), (true, false));
    }
  });

  test('links and rooms open for somebody without an account', () async {
    final (_, link) = server.answer(
      seoyeon.id,
      'POST',
      '/v1/friend-links',
      body: {'kind': 'ONE'},
    );
    final (_, room) = server.answer(
      seoyeon.id,
      'POST',
      '/v1/friend-rooms',
      body: {'name': '51병동'},
    );
    String tokenOf(Object? value) =>
        ((value! as Map<String, dynamic>)['url'] as String).split('/').last;
    final api = await signIn(null);
    expect(dataOf(await api.openLink(tokenOf(link))).ownerName, '서연');
    expect(dataOf(await api.openRoomLink(tokenOf(room))).name, '51병동');
    expect(strangers, hasLength(2));

    // The rest stays on the phone rather than being asked for in vain.
    strangers.clear();
    expect(await api.getFriends(), isA<RequestFail>());
    expect(await api.acceptLink(tokenOf(link)), isA<RequestFail>());
    expect(strangers, isEmpty);
  });

  test('rooms', () async {
    final api = await signIn(me);
    var room = dataOf(await api.openRoom('51병동 동기'));
    expect(room.code, hasLength(4));
    expect((room.isHosting, room.status), (true, FriendRoomStatus.open));
    server
      ..answer(
        jiu.id,
        'POST',
        '/v1/friend-rooms/open/${server.tokenOf(room.id)}/join',
      )
      ..answer(
        seoyeon.id,
        'POST',
        '/v1/friend-rooms/open/${server.tokenOf(room.id)}/join',
      );
    expect(
      statusOf(await api.completeRoom(room.id, [room.members.single.id])),
      409,
      reason: 'two came in unseen',
    );
    room = dataOf(await api.getRoom(room.id));
    expect([for (final member in room.members) member.name], ['나', '지우', '서연']);
    expect(
      dataOf(await api.removeFromRoom(room.id, room.members.last.id)),
      isTrue,
    );
    room = dataOf(await api.getRoom(room.id));
    final done = dataOf(
      await api.completeRoom(room.id, [for (final m in room.members) m.id]),
    );
    expect(done.status, FriendRoomStatus.completed);
    final group = dataOf(await api.getGroups()).single;
    expect(
      (group.id, group.name, group.isGathering),
      (done.groupId, '51병동 동기', true),
    );
    expect(
      dataOf(await api.saveStartDate(group.id, dutyDate('2027-03-02'))),
      isTrue,
    );
    expect(
      dataOf(await api.getGroups()).single.startOn,
      dutyDate('2027-03-02'),
    );

    // Into somebody else's, by its number.
    final (_, theirs) = server.answer(
      seoyeon.id,
      'POST',
      '/v1/friend-rooms',
      body: {'name': '신규 모임'},
    );
    final code = (theirs! as Map<String, dynamic>)['code'] as String;
    final found = dataOf(await api.findRoom(code));
    expect(
      (found.hostName, found.memberCount, found.isJoined),
      ('서연', 1, false),
    );
    final joined = dataOf(await api.joinRoom(found.token));
    expect(joined.members.last.isMe, isTrue);
    for (var i = 0; i < 5; i++) {
      expect(statusOf(await api.findRoom('0000')), 404);
    }
    expect(statusOf(await api.findRoom(code)), 429);
  });

  test('meeting, names, blocks and the roster without the app', () async {
    final id = server.connect(me, seoyeon);
    final api = await signIn(me);
    final day = dutyDate('2026-12-20');
    final saved = dataOf(
      await api.saveMeetup(
        Meetup(
          day: day,
          isSettled: true,
          guests: [MeetupGuest(friendId: id, name: '서연')],
        ),
      ),
    );
    expect(saved.guests.single.comes, isNull);
    expect(dataOf(await api.getMeetups()).on(day)?.isSettled, isTrue);
    expect(dataOf(await api.cancelMeetup(day)), isTrue);
    server.answer(
      seoyeon.id,
      'PUT',
      '/v1/meetups/2026-12-21',
      body: {
        'friendIds': [server.connect(seoyeon, me)],
        'settled': false,
      },
    );
    final invitation = dataOf(await api.getMeetups()).invited.single;
    expect(
      dataOf(await api.answerInvitation(invitation.id, comes: true)),
      isTrue,
    );

    expect(dataOf(await api.getMyProfile()).isChosen, isFalse);
    expect(dataOf(await api.saveMyName(' 민지 ')).name, '민지');
    expect(dataOf(await api.getMyProfile()).isChosen, isTrue);

    expect(dataOf(await api.getDutyLink()).url, isNull);
    final link = dataOf(
      await api.openDutyLink(hidesPast: true, showsSleep: false),
    );
    expect(link.url, startsWith('https://www.dutyit.net/d/'));
    expect(link.showsSleep, isFalse);
    expect(dataOf(await api.closeDutyLink()), isTrue);

    expect(dataOf(await api.block(friendId: id)), isTrue);
    final blocked = dataOf(await api.getBlocked()).single;
    expect(blocked.name, '서연');
    expect(dataOf(await api.unblock(blocked.id)), isTrue);
    expect(dataOf(await api.getBlocked()), isEmpty);
    final request = server.request(jiu, me);
    expect(
      dataOf(await api.report(ReportReason.profile, requestId: request)),
      isTrue,
    );
    expect(server.reports.single, (me.id, jiu.id, 'OFFENSIVE_PROFILE'));
    expect(strangers, isEmpty);
  });
}
