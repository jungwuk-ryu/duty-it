import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/friend_line.dart';
import '../../../helpers/memory_box.dart';

/// My phone, with 서연 and 지우 as friends and 하은 asking to be one.
class _Phone {
  _Phone({MemoryStorage? storage}) : storage = storage ?? MemoryStorage() {
    server = FakeFriendServer(now: () => now);
    me = server.add('나');
    seoyeon = server.add('서연');
    jiu = server.add('지우');
    haeun = server.add('하은');
    toSeoyeon = server.connect(me, seoyeon);
    toJiu = server.connect(me, jiu);
    line = FriendLine(server, me: me);
  }

  final MemoryStorage storage;
  DateTime now = dutyTime('2026-12-08 12:00');
  late final FakeFriendServer server;
  late final FriendLine line;
  late final FakePerson me, seoyeon, jiu, haeun;

  /// The numbers they have for me.
  late final int toSeoyeon, toJiu;

  final auth = StreamController<String?>.broadcast(sync: true);
  var isOffered = true;
  String? uid = 'A';
  late DutyStore store;
  late FriendService service;

  Future<void> open({DutyRole? role = DutyRole.nurse}) async {
    final duties = LocalBox.open(MemoryStorage());
    await duties.initStorage;
    store = DutyStore(box: duties)..onInit();
    if (role != null) store.saveSettings(DutySpaceSettings(role: role));
    service = FriendService(
      store: store,
      api: FriendApi(line),
      isOffered: () => isOffered,
      currentUid: () => uid,
      authChanges: auth.stream,
      now: () => now.subtract(const Duration(hours: 9)),
      box: LocalBox.open(storage),
    )..onInit();
    await settle();
  }

  void signIn(String? uid) {
    this.uid = uid;
    auth.add(uid);
  }

  List<String> get names => [
    for (final friend in service.book.value.friends) friend.name,
  ];

  Friend friend(String name) =>
      service.book.value.friends.firstWhere((friend) => friend.name == name);

  String? dutyOf(String name, String day) => service.book.value
      .rosterOf(friend(name).id)
      .typeOn(dutyDate(day))
      ?.letter;

  /// Whether the phone itself remembers the friends.
  bool get isKept => storage.saved.containsKey('book');
}

/// Lets all that is under way come to its end. The test's clock stands still.
Future<void> settle() async {
  for (var i = 0; i < 50; i++) {
    await null;
  }
}

/// Runs [body] with a phone that is put away afterwards.
void _on(String what, Future<void> Function(_Phone phone, WidgetTester) body) =>
    testWidgets(what, (tester) async {
      final phone = _Phone();
      await body(phone, tester);
      phone.service.onClose();
      await tester.pump(const Duration(seconds: 10));
    });

void main() {
  _on('brings in everybody with what they show', (phone, _) async {
    phone.server.share(phone.jiu, phone.me, {'daysOff': false, 'status': true});
    phone.seoyeon.works('2026-12-07', 'N O D');
    phone.jiu.works('2026-12-08', 'D O');
    phone.server.request(phone.haeun, phone.me);
    await phone.open();

    expect(phone.names, ['서연', '지우']);
    expect(phone.dutyOf('서연', '2026-12-07'), 'N');
    expect(phone.dutyOf('지우', '2026-12-08'), 'D');
    expect(phone.dutyOf('지우', '2026-12-09'), isNull, reason: 'not shown');
    expect(phone.friend('지우').status, 'WORKING');
    expect(phone.friend('서연').status, isNull);
    final requests = phone.service.book.value.requests;
    expect(requests.received.single.name, '하은');
    expect(requests.received.single.requestedAt, dutyTime('2026-12-08 12:00'));
    expect(phone.service.isOffered.value, isTrue);
    expect(phone.service.isBehind.value, isFalse);
    expect(
      phone.line.asked,
      contains('GET /v1/friends/duties?from=2026-11-30&to=2027-01-31'),
    );
  });

  _on('puts favorites first', (phone, _) async {
    await phone.open();
    final saved = phone.service.setFavorite(
      phone.friend('지우').id,
      isFavorite: true,
    );
    expect(phone.names, ['지우', '서연'], reason: 'before the server knows');
    expect(await saved, isA<RequestSuccess<bool>>());
    expect(
      phone.line.told.single,
      'PATCH /v1/friends {"friendIds":[${phone.toJiu}],"favorite":true}',
    );
  });

  _on('asks nothing where there is nothing to get', (phone, _) async {
    phone.isOffered = false;
    await phone.open();
    expect(phone.line.asked, isEmpty);
    expect(phone.service.isOffered.value, isFalse);

    // The server has learned of friends meanwhile.
    phone.isOffered = true;
    await phone.service.check();
    expect(phone.names, ['서연', '지우']);
  });

  _on('leaves the server alone for guests and non-nurses', (phone, _) async {
    phone.uid = null;
    await phone.open(role: null);
    expect(phone.line.asked, isEmpty);
    expect(phone.service.isOffered.value, isTrue);
    expect(phone.service.isSignedIn.value, isFalse);

    phone.signIn('A');
    await settle();
    expect(phone.line.asked, isEmpty, reason: 'may be no nurse at all');
    phone.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await settle();
    expect(phone.names, ['서연', '지우']);
  });

  testWidgets('a server without friends has none on the screen', (_) async {
    final storage = MemoryStorage();
    final old = _Phone(storage: storage);
    old.line.trouble = 404;
    await old.open();
    expect(old.service.isOffered.value, isFalse);
    expect(old.service.isBehind.value, isFalse);
    old.service.onClose();

    // Nor at the next start, until it answers.
    final next = _Phone(storage: storage)..line.holdsBack = Completer();
    await next.open();
    expect(next.service.isOffered.value, isFalse);
    next.line.holdsBack!.complete();
    await settle();
    expect(next.service.isOffered.value, isTrue);
    expect(next.names, ['서연', '지우']);
    next.service.onClose();
  });

  testWidgets('has them without the server, for the same account', (_) async {
    final storage = MemoryStorage();
    final first = _Phone(storage: storage);
    first.seoyeon.works('2026-12-07', 'N O D');
    await first.open();
    await first.service.saveGroup(name: '스터디', friendIds: [first.toJiu]);
    expect(first.isKept, isTrue);
    first.service.onClose();

    final away = _Phone(storage: storage)..line.trouble = 0;
    await away.open();
    expect(away.names, ['서연', '지우']);
    expect(away.dutyOf('서연', '2026-12-07'), 'N');
    expect(away.service.book.value.groups.single.name, '스터디');
    expect(away.service.isBehind.value, isTrue);
    expect(
      away.service.book.value.at!.toUtc(),
      dutyTime('2026-12-08 03:00'),
      reason: 'it says how old that is',
    );

    // Nobody else gets to see them.
    away.signIn('B');
    await settle();
    expect(away.names, isEmpty);
    expect(away.isKept, isFalse);
    away.service.onClose();
  });

  _on('forgets everybody with the sign-out', (phone, _) async {
    await phone.open();
    phone.signIn(null);
    await settle();
    expect(phone.names, isEmpty);
    expect(phone.isKept, isFalse);
    expect(phone.service.isSignedIn.value, isFalse);
  });

  testWidgets('starts over from what another version wrote', (_) async {
    final storage = MemoryStorage()
      ..saved = {
        'owner': 'A',
        'book': <String, dynamic>{'friends': 'none'},
      };
    final phone = _Phone(storage: storage);
    await phone.open();
    expect(phone.names, ['서연', '지우']);
    phone.service.onClose();
  });

  _on('goes back to how it was when the server refuses', (phone, _) async {
    await phone.open();
    phone.line
      ..trouble = 500
      ..troubledAt = 'PATCH';
    final result = phone.service.setSharing(
      [phone.toSeoyeon],
      SharePart.sleep,
      isShown: true,
    );
    expect(phone.friend('서연').shares.shows(SharePart.sleep), isTrue);
    expect(await result, isA<RequestFail>());
    expect(phone.friend('서연').shares, Sharing.usual);
  });

  _on('shows a part to several at once, and nothing else', (phone, _) async {
    await phone.open();
    phone.server.share(phone.me, phone.jiu, {'status': true});
    await phone.service.setSharing(
      [phone.toSeoyeon, phone.toJiu],
      SharePart.duty,
      isShown: false,
    );
    expect(
      phone.line.told.single,
      'PATCH /v1/friends {"friendIds":[${phone.toSeoyeon},${phone.toJiu}],'
      '"shares":{"duty":false}}',
    );
    expect(phone.server.sharesOf(phone.me, phone.jiu), {
      'duty': false,
      'daysOff': true,
      'sleep': false,
      'status': true,
    }, reason: 'another phone of mine changed that one');
  });

  _on('an answer from before a change does not undo it', (phone, _) async {
    await phone.open();
    phone.line.holdsBack = Completer();
    final refreshed = phone.service.refresh();
    await settle();
    phone.line.holdsBack!.complete();
    phone.line.holdsBack = null;
    final saved = phone.service.setFavorite(phone.toJiu, isFavorite: true);
    await (refreshed, saved).wait;
    expect(phone.names, ['지우', '서연']);
  });

  group('ending a friendship', () {
    const waits = Duration(seconds: 5);

    _on('reaches the server once it is final', (phone, tester) async {
      phone.server.connect(phone.me, phone.haeun);
      await phone.open();
      await phone.service.saveGroup(
        name: '스터디',
        friendIds: [phone.toSeoyeon, phone.toJiu],
      );
      phone.line.asked.clear();

      phone.service.endFriendship(phone.friend('지우'));
      expect(phone.names, ['서연', '하은']);
      expect(phone.service.book.value.groups.single.friendIds, [
        phone.toSeoyeon,
      ]);
      await tester.pump(waits);
      expect(phone.line.told, isEmpty);
      await phone.service.refresh();
      expect(phone.names, ['서연', '하은'], reason: 'not back with an answer');

      await tester.pump(const Duration(seconds: 2));
      expect(phone.line.told, ['DELETE /v1/friends/${phone.toJiu}']);
      expect(phone.server.areFriends(phone.jiu, phone.me), isFalse);
    });

    _on('can be taken back without anybody noticing', (phone, tester) async {
      await phone.open();
      phone.service.endFriendship(phone.friend('지우'));
      phone.service.undo.undo();
      expect(phone.names, ['서연', '지우']);
      await tester.pump(const Duration(minutes: 1));
      expect(phone.line.told, isEmpty);

      // Also after the server told of the rest meanwhile.
      phone.service.endFriendship(phone.friend('지우'));
      phone.server.connect(phone.me, phone.haeun);
      await phone.service.refresh();
      phone.service.undo.undo();
      await settle();
      expect(phone.names, ['서연', '지우', '하은']);
      expect(phone.line.told, isEmpty);
    });

    _on('does not wait for an app that is put away', (phone, tester) async {
      await phone.open();
      phone.service.block(phone.friend('지우'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(phone.line.told, isEmpty);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle();
      expect(phone.line.told, [
        'POST /v1/user-blocks {"friendId":${phone.toJiu},'
            '"friendRequestId":null}',
      ]);
      expect(phone.server.hasBlocked(phone.me, phone.jiu), isTrue);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    _on('sends the one before when the next follows', (phone, tester) async {
      await phone.open();
      phone.service
        ..endFriendship(phone.friend('지우'))
        ..endFriendship(phone.friend('서연'));
      await settle();
      expect(phone.line.told, ['DELETE /v1/friends/${phone.toJiu}']);
      phone.service.undo.undo();
      expect(phone.names, ['서연']);
    });

    _on('is final before the sign-out', (phone, _) async {
      await phone.open();
      phone.service.endFriendship(phone.friend('지우'));
      await phone.service.finish();
      expect(phone.server.areFriends(phone.jiu, phone.me), isFalse);
    });

    _on('brings them back when the server cannot', (phone, tester) async {
      await phone.open();
      phone.line
        ..trouble = 503
        ..troubledAt = 'DELETE';
      phone.service.endFriendship(phone.friend('지우'));
      await tester.pump(const Duration(seconds: 7));
      expect(phone.names, ['서연', '지우']);
    });

    _on('by reporting is not held back', (phone, _) async {
      await phone.open();
      await phone.service.report(phone.friend('지우'), ReportReason.harassment);
      expect(phone.names, ['서연']);
      expect(phone.server.reports, [(phone.me.id, phone.jiu.id, 'HARASSMENT')]);
      expect(phone.server.hasBlocked(phone.me, phone.jiu), isTrue);
    });
  });

  _on('keeps groups', (phone, _) async {
    await phone.open();
    await phone.service.saveGroup(name: '스터디', friendIds: [phone.toJiu]);
    final group = phone.service.book.value.groups.single;
    expect(group.name, '스터디');
    expect(group.friendIds, [phone.toJiu]);

    await phone.service.saveGroup(
      id: group.id,
      name: '여행',
      friendIds: [phone.toJiu, phone.toSeoyeon],
    );
    final changed = phone.service.book.value.groups.single;
    expect((changed.id, changed.name), (group.id, '여행'));
    expect(phone.service.book.value.groupsOf(phone.toSeoyeon), [changed]);

    phone.line
      ..trouble = 0
      ..troubledAt = 'DELETE';
    expect(await phone.service.deleteGroup(group.id), isA<RequestFail>());
    expect(phone.service.book.value.groups, hasLength(1));
    phone.line.trouble = null;
    await phone.service.deleteGroup(group.id);
    expect(phone.service.book.value.groups, isEmpty);
    expect(phone.names, ['서연', '지우']);
  });

  _on('answers those who ask', (phone, _) async {
    phone.haeun.works('2026-12-08', 'E');
    final minji = phone.server.add('민지');
    final yuna = phone.server.add('유나');
    phone.server
      ..request(phone.haeun, phone.me)
      ..request(minji, phone.me)
      ..request(yuna, phone.me)
      ..request(phone.me, phone.server.add('소라'));
    await phone.open();
    FriendRequest from(String name) => phone
        .service
        .book
        .value
        .requests
        .received
        .firstWhere((request) => request.name == name);

    final accepted = await phone.service.acceptRequest(from('하은'));
    expect(phone.names, ['서연', '지우', '하은']);
    expect(phone.dutyOf('하은', '2026-12-08'), 'E');
    expect((accepted as RequestSuccess<int?>).data, phone.friend('하은').id);

    await phone.service.dropRequest(from('민지'));
    await phone.service.blockRequest(from('유나'));
    final requests = phone.service.book.value.requests;
    expect(requests.received, isEmpty);
    expect(requests.sent.single.name, '소라');
    await phone.service.dropRequest(requests.sent.single);
    expect(phone.server.areFriends(phone.me, minji), isFalse);
    expect(phone.server.hasBlocked(phone.me, yuna), isTrue);
    await phone.service.refresh();
    expect(phone.service.book.value.requests.received, isEmpty);
    expect(phone.service.book.value.requests.sent, isEmpty);
  });

  _on('meets friends', (phone, tester) async {
    await phone.open();
    final day = dutyDate('2026-12-20');
    await phone.service.saveMeetup(
      Meetup(
        day: day,
        isSettled: false,
        freeFrom: 14 * 60,
        guests: [
          for (final friend in phone.service.book.value.friends)
            MeetupGuest(friendId: friend.id, name: friend.name),
        ],
      ),
    );
    expect(
      phone.line.told.single,
      'PUT /v1/meetups/2026-12-20 {"friendIds":[${phone.toSeoyeon},'
      '${phone.toJiu}],"settled":false,"freeFromMinute":840,'
      '"freeUntilMinute":null}',
    );

    // 지우 can come.
    final theirs = phone.server.answer(phone.jiu.id, 'GET', '/v1/meetups');
    final invitation = Meetups.fromValue(theirs.$2! as Map<String, dynamic>)
        .invited
        .single;
    expect((invitation.name, invitation.freeFrom), ('나', 840));
    phone.server.answer(
      phone.jiu.id,
      'PUT',
      '/v1/meetups/invitations/${invitation.id}/answer',
      body: {'answer': 'YES'},
    );
    await phone.service.refresh();
    final meetup = phone.service.book.value.meetups.on(day)!;
    expect(
      [for (final guest in meetup.guests) (guest.name, guest.comes)],
      [('서연', null), ('지우', true)],
    );

    phone.line.asked.clear();
    phone.service.cancelMeetup(meetup);
    expect(phone.service.book.value.meetups.on(day), isNull);
    phone.service.undo.undo();
    expect(phone.service.book.value.meetups.on(day), meetup);
    phone.service.cancelMeetup(meetup);
    await tester.pump(const Duration(seconds: 7));
    expect(phone.line.told, ['DELETE /v1/meetups/2026-12-20']);
  });

  _on('answers a friend who asks for a day', (phone, _) async {
    phone.server.answer(
      phone.seoyeon.id,
      'PUT',
      '/v1/meetups/2026-12-20',
      body: {
        'friendIds': [phone.server.connect(phone.seoyeon, phone.me)],
        'settled': true,
        'freeFromMinute': null,
        'freeUntilMinute': null,
      },
    );
    await phone.open();
    final invitation = phone.service.book.value.meetups.invited.single;
    expect((invitation.friendId, invitation.comes), (phone.toSeoyeon, null));
    await phone.service.answer(invitation, comes: false);
    expect(phone.service.book.value.meetups.invited.single.comes, isFalse);
    await phone.service.refresh();
    expect(phone.service.book.value.meetups.invited.single.comes, isFalse);
  });

  _on('reads other months of a friend when they are looked at', (
    phone,
    _,
  ) async {
    final id = phone.server.connect(phone.me, phone.haeun, since: '2026-10-01');
    phone.haeun
      ..works('2026-10-31', 'N O')
      ..works('2026-12-08', 'D');
    await phone.open();
    phone.line.asked.clear();
    await phone.service.loadMonth(id, dutyDate('2027-01-01'));
    expect(phone.line.asked, isEmpty, reason: 'it is there from the start');

    await phone.service.loadMonth(id, dutyDate('2026-11-01'));
    await phone.service.loadMonth(id, dutyDate('2026-11-01'));
    expect(phone.line.asked, [
      'GET /v1/friends/duties?from=2026-10-31&to=2026-11-30&friendIds=$id',
    ]);
    final roster = phone.service.book.value.rosterOf(id);
    expect(roster.on(dutyDate('2026-11-01'))!.freeFrom, 14 * 60);
    await phone.service.refresh();
    expect(phone.dutyOf('하은', '2026-10-31'), 'N', reason: 'it stays');
    expect(phone.dutyOf('하은', '2026-12-08'), 'D');

    // It may have changed since everything was read again.
    phone.haeun.works('2026-10-31', 'E');
    await phone.service.loadMonth(id, dutyDate('2026-11-01'));
    expect(phone.dutyOf('하은', '2026-10-31'), 'E');
  });

  testWidgets('remembers whose days stand under mine', (_) async {
    final storage = MemoryStorage();
    final first = _Phone(storage: storage);
    await first.open();
    expect(first.service.beside, isNull);
    first.service.layBeside(first.toSeoyeon);
    expect(first.service.beside!.name, '서연');
    await settle();
    first.service.onClose();

    final next = _Phone(storage: storage);
    await next.open();
    expect(next.service.beside!.name, '서연');
    // Not once we are no friends, even if it can still be taken back.
    next.service.endFriendship(next.friend('서연'));
    expect(next.service.beside, isNull);
    next.service.undo.undo();
    expect(next.service.beside!.name, '서연');

    // It is of no use to another account.
    next.signIn('B');
    await settle();
    next.signIn('A');
    await settle();
    expect(next.names, ['서연', '지우']);
    expect(next.service.beside, isNull);
    next.service.onClose();
  });

  _on('takes a crowd in parts', (phone, _) async {
    for (var i = 0; i < 900; i++) {
      final other = phone.server.add('친구$i');
      phone.server.connect(phone.me, other);
      if (i == 899) other.works('2026-12-08', 'D');
    }
    await phone.open();
    expect(phone.names, hasLength(902));
    final asked = phone.line.asked.where((line) => line.contains('friendIds'));
    expect(asked, hasLength(3));
    expect(asked.map((line) => line.length), everyElement(lessThan(6000)));
    expect(phone.dutyOf('친구899', '2026-12-08'), 'D');
  });

  _on('says when the rosters are from before', (phone, _) async {
    phone.seoyeon.works('2026-12-08', 'D');
    await phone.open();
    phone.now = dutyTime('2026-12-08 14:00');
    phone.line
      ..trouble = 503
      ..troubledAt = 'GET /v1/friends/duties';
    await phone.service.refreshIfOld();
    expect(phone.service.isBehind.value, isTrue);
    expect(phone.dutyOf('서연', '2026-12-08'), 'D');
    expect(phone.service.book.value.at!.toUtc(), dutyTime('2026-12-08 03:00'));
    phone.line.trouble = null;
    await phone.service.refreshIfOld();
    expect(phone.service.isBehind.value, isFalse);
  });

  _on('knows the name friends see, until the account changes', (
    phone,
    _,
  ) async {
    phone.me.hasChosen = false;
    await phone.open();
    expect(phone.service.profile.value, isNull);
    await phone.service.loadProfile();
    expect(phone.service.profile.value!.isChosen, isFalse);
    await phone.service.saveMyName('김듀잇');
    expect(phone.service.profile.value!.name, '김듀잇');
    expect(phone.service.profile.value!.isChosen, isTrue);

    phone.line.me = phone.haeun;
    phone.signIn('B');
    await settle();
    expect(phone.service.profile.value, isNull);
    await phone.service.loadProfile();
    expect(phone.service.profile.value!.name, '하은');
  });

  _on('reports somebody who only asked, and blocks them', (phone, _) async {
    phone.server.request(phone.haeun, phone.me);
    await phone.open();
    final request = phone.service.book.value.requests.received.single;
    await phone.service.reportRequest(request, ReportReason.harassment);
    expect(phone.service.book.value.requests.received, isEmpty);
    expect(phone.server.reports, hasLength(1));
    expect(phone.server.hasBlocked(phone.me, phone.haeun), isTrue);
  });

  group('a room', () {
    /// A room 서연 has open.
    int openRoom(_Phone phone) {
      final (_, room) = phone.server.answer(
        phone.seoyeon.id,
        'POST',
        '/v1/friend-rooms',
        body: {'name': '61병동'},
      );
      return (room! as Map)['id'] as int;
    }

    _on('is left when its host puts me out', (phone, _) async {
      await phone.open();
      final room = phone.service.room;
      final id = openRoom(phone);
      await room.join(phone.server.tokenOf(id));
      expect(room.isOpen, isTrue);
      final me = room.room.value!.members.firstWhere((member) => member.isMe);
      phone.server.answer(
        phone.seoyeon.id,
        'DELETE',
        '/v1/friend-rooms/$id/members/${me.id}',
      );
      await room.look();
      expect(room.room.value, isNull);
    });

    _on('stays while the server is silent', (phone, _) async {
      await phone.open();
      final room = phone.service.room;
      await room.join(phone.server.tokenOf(openRoom(phone)));
      phone.line.trouble = 0;
      await room.look();
      expect(room.isOpen, isTrue);
      expect(room.room.value!.members, hasLength(2));
    });

    _on('belongs to the account', (phone, _) async {
      await phone.open();
      await phone.service.room.join(phone.server.tokenOf(openRoom(phone)));
      phone.line.me = phone.haeun;
      phone.signIn('B');
      await settle();
      expect(phone.service.room.room.value, isNull);
    });
  });

  test('a book reads back as it was written', () {
    final roster = SharedRoster.fromValue(const {
      'duties': [
        {
          'kind': 'NIGHT',
          'letter': 'N',
          'name': '나이트',
          'startMinute': 1380,
          'endMinute': 420,
          'partial': false,
          'freeFromMinute': null,
          'dates': ['2026-12-07'],
        },
      ],
      'sleeps': [
        {
          'startMinute': 420,
          'endMinute': 840,
          'dates': ['2026-12-08'],
        },
      ],
    });
    expect(
      SharedRoster.fromValue(roster.toValue()).toValue(),
      roster.toValue(),
    );
  });
}
