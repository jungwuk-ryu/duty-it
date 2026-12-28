import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';

class _User extends Fake implements User {
  _User(this.uid);
  @override
  final String uid;
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async => uid;
}

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  AppUser? appUser;
  @override
  var listsDevices = true;
  @override
  Future<void> syncAnalyticsUserId() async {}
}

T _data<T>(RequestResult<T> result) => (result as RequestSuccess<T>).data;
int? _status(RequestResult<Object?> result) =>
    (result as RequestFail).response?.statusCode;

/// Every address the way it goes over the line, against a server that answers
/// as the real one does.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late FakeFriendServer server;
  late FakePerson me, seoyeon, jiu;
  late List<String> strangers;

  Future<FriendApi> signIn(FakePerson? person) async {
    final line = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => line.close(force: true));
    dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${line.port}/api');
    line.listen((request) async {
      final text = await utf8.decoder.bind(request).join();
      final path = request.uri.path.replaceFirst('/api', '');
      final bearer = request.headers.value('authorization');
      if (bearer == null) strangers.add('${request.method} $path');
      final (status, answer) = path.contains('/auth/')
          ? (
              200,
              {
                'accessToken': 'access',
                'user': {'id': person!.id},
              },
            )
          : server.answer(
              bearer == null ? null : person?.id,
              request.method,
              path,
              query: request.uri.queryParameters,
              body: text.isEmpty ? null : jsonDecode(text),
            );
      request.response.statusCode = status;
      if (answer != null) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(answer));
      }
      await request.response.close();
    });
    final auth = Get.put<AuthService>(_Auth()) as _Auth;
    if (person != null) auth.appUser = AppUser(id: person.id, nickname: '나');
    final client = ApiClient(
      currentFirebaseUser: () => person == null ? null : _User('${person.id}'),
      readDevice: () async => null,
    )..onInit();
    addTearDown(Get.reset);
    if (person != null) await client.loginAndRefreshToken();
    strangers.clear();
    return FriendApi(client);
  }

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
    expect(_data(await api.getFriends()).single.name, '서연');
    expect(
      _data(
        await api.updateFriends(
          [id],
          isFavorite: true,
          shares: {SharePart.sleep: true},
        ),
      ),
      isTrue,
    );
    final friend = _data(await api.getFriends()).single;
    expect(friend.isFavorite, isTrue);
    expect(friend.shares.parts, {
      SharePart.duty,
      SharePart.daysOff,
      SharePart.sleep,
    });
    final rosters = _data(
      await api.getRosters(
        ids: [id],
        from: dutyDate('2026-12-01'),
        to: dutyDate('2026-12-31'),
      ),
    );
    expect(rosters[id]!.days, hasLength(3));

    final group = _data(await api.saveGroup(name: '스터디', friendIds: [id]));
    final renamed = await api.saveGroup(
      id: group.id,
      name: '여행',
      friendIds: [],
    );
    expect(_data(renamed).friendIds, isEmpty);
    expect(_data(await api.getGroups()).single.name, '여행');
    expect(
      _status(await api.saveStartDate(group.id, dutyDate('2027-03-02'))),
      409,
      reason: 'only for those who met in a room',
    );
    expect(_data(await api.deleteGroup(group.id)), isTrue);
    expect(_data(await api.deleteGroup(group.id)), isTrue);
    expect(_data(await api.endFriendship(id)), isTrue);
    expect(_data(await api.getFriends()), isEmpty);
    expect(strangers, isEmpty);
  });

  test('links and requests', () async {
    final api = await signIn(me);
    final link = _data(await api.createLink(FriendLinkKind.many));
    expect(link.url, startsWith('https://www.dutyit.net/f/'));
    final mine = link.url.split('/').last;
    final preview = _data(await api.openLink(mine));
    expect((preview.ownerName, preview.isMine), ('나', true));
    expect(preview.isInstant, isFalse);
    expect(_status(await api.acceptLink(mine)), 400);

    // 지우 opens it, and I am asked.
    server.answer(jiu.id, 'POST', '/v1/friend-links/open/$mine/accept');
    final request = _data(await api.getRequests()).received.single;
    expect(request.name, '지우');
    expect(_data(await api.acceptRequest(request.id)), isNotNull);
    expect(_status(await api.acceptRequest(request.id)), 404);
    expect(_data(await api.closeLink(link.id)), isTrue);
    expect(_status(await api.openLink(mine)), 404);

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
    final shown = _data(await api.openLink(token));
    expect(shown.roster.typeOn(dutyDate('2026-12-09'))?.letter, 'D');
    expect(shown.roster.typeOn(dutyDate('2026-12-07')), isNull);
    expect(_data(await api.acceptLink(token)), isNotNull);
    expect(server.areFriends(me, seoyeon), isTrue);
    expect(strangers, isEmpty);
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
    expect(_data(await api.openLink(tokenOf(link))).ownerName, '서연');
    expect(_data(await api.openRoomLink(tokenOf(room))).name, '51병동');
    expect(strangers, hasLength(2));

    // The rest stays on the phone rather than being asked for in vain.
    strangers.clear();
    expect(await api.getFriends(), isA<RequestFail>());
    expect(await api.acceptLink(tokenOf(link)), isA<RequestFail>());
    expect(strangers, isEmpty);
  });

  test('rooms', () async {
    final api = await signIn(me);
    var room = _data(await api.openRoom('51병동 동기'));
    expect(room.code, hasLength(4));
    expect((room.isHosting, room.status), (true, FriendRoomStatus.open));
    server
      ..answer(jiu.id, 'POST', '/v1/friend-rooms/open/room${room.id}/join')
      ..answer(seoyeon.id, 'POST', '/v1/friend-rooms/open/room${room.id}/join');
    expect(
      _status(await api.completeRoom(room.id, [room.members.single.id])),
      409,
      reason: 'two came in unseen',
    );
    room = _data(await api.getRoom(room.id));
    expect([for (final member in room.members) member.name], ['나', '지우', '서연']);
    expect(
      _data(await api.removeFromRoom(room.id, room.members.last.id)),
      isTrue,
    );
    room = _data(await api.getRoom(room.id));
    final done = _data(
      await api.completeRoom(room.id, [for (final m in room.members) m.id]),
    );
    expect(done.status, FriendRoomStatus.completed);
    final group = _data(await api.getGroups()).single;
    expect(
      (group.id, group.name, group.isGathering),
      (done.groupId, '51병동 동기', true),
    );
    expect(
      _data(await api.saveStartDate(group.id, dutyDate('2027-03-02'))),
      isTrue,
    );
    expect(_data(await api.getGroups()).single.startOn, dutyDate('2027-03-02'));

    // Into somebody else's, by its number.
    final (_, theirs) = server.answer(
      seoyeon.id,
      'POST',
      '/v1/friend-rooms',
      body: {'name': '신규 모임'},
    );
    final code = (theirs! as Map<String, dynamic>)['code'] as String;
    final found = _data(await api.findRoom(code));
    expect(
      (found.hostName, found.memberCount, found.isJoined),
      ('서연', 1, false),
    );
    final joined = _data(await api.joinRoom(found.token));
    expect(joined.members.last.isMe, isTrue);
    for (var i = 0; i < 5; i++) {
      expect(_status(await api.findRoom('0000')), 404);
    }
    expect(_status(await api.findRoom(code)), 429);
  });

  test('meeting, names, blocks and the roster without the app', () async {
    final id = server.connect(me, seoyeon);
    final api = await signIn(me);
    final day = dutyDate('2026-12-20');
    final saved = _data(
      await api.saveMeetup(
        Meetup(
          day: day,
          isSettled: true,
          guests: [MeetupGuest(friendId: id, name: '서연')],
        ),
      ),
    );
    expect(saved.guests.single.comes, isNull);
    expect(_data(await api.getMeetups()).on(day)?.isSettled, isTrue);
    expect(_data(await api.cancelMeetup(day)), isTrue);
    server.answer(
      seoyeon.id,
      'PUT',
      '/v1/meetups/2026-12-21',
      body: {
        'friendIds': [server.connect(seoyeon, me)],
        'settled': false,
      },
    );
    final invitation = _data(await api.getMeetups()).invited.single;
    expect(
      _data(await api.answerInvitation(invitation.id, comes: true)),
      isTrue,
    );

    expect(_data(await api.getMyProfile()).isChosen, isFalse);
    expect(_data(await api.saveMyName(' 민지 ')).name, '민지');
    expect(_data(await api.getMyProfile()).isChosen, isTrue);

    expect(_data(await api.getDutyLink()).url, isNull);
    final link = _data(
      await api.openDutyLink(hidesPast: true, showsSleep: false),
    );
    expect(link.url, startsWith('https://www.dutyit.net/d/'));
    expect(link.showsSleep, isFalse);
    expect(_data(await api.closeDutyLink()), isTrue);

    expect(_data(await api.block(friendId: id)), isTrue);
    final blocked = _data(await api.getBlocked()).single;
    expect(blocked.name, '서연');
    expect(_data(await api.unblock(blocked.id)), isTrue);
    expect(_data(await api.getBlocked()), isEmpty);
    final request = server.request(jiu, me);
    expect(
      _data(await api.report(ReportReason.profile, requestId: request)),
      isTrue,
    );
    expect(server.reports.single, (me.id, jiu.id, 'OFFENSIVE_PROFILE'));
    expect(strangers, isEmpty);
  });
}
