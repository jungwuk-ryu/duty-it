import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/services/friends/ward_api.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/fake_ward_server.dart';
import '../../../helpers/server_line.dart';

/// Every address the way it goes over the line, against a server that answers
/// as the real one does.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late FakeFriendServer server;
  late FakeWardServer wards;
  late FakePerson me, yerin, yujin;
  late List<String> strangers;
  final december = dutyDate('2026-12-01');

  Future<WardApi> signIn(FakePerson? person) async =>
      WardApi(await dial(server, person, strangers));

  setUp(() {
    strangers = [];
    server = FakeFriendServer(now: () => dutyTime('2026-12-08 12:00'));
    wards = server.wards!;
    me = server.add('김하린');
    yerin = server.add('강예린');
    yujin = server.add('최유진');
  });

  test('opening a ward and looking after it', () async {
    final api = await signIn(me);
    expect(dataOf(await api.getAll()).wards, isEmpty);
    final ward = dataOf(
      await api.create(
        hospital: '가나대학교병원',
        name: '72병동',
        myName: '김하린',
        visibility: WardVisibility.joinedMonth,
        asksFirst: true,
        isOpenToUploads: false,
      ),
    ).ward!;
    expect((ward.hospital, ward.name), ('가나대학교병원', '72병동'));
    expect((ward.me.isOwner, ward.me.canUpload), (true, true));
    expect((ward.asksFirst, ward.isOpenToUploads), (true, false));

    // Two would like to come in.
    final there = wards.wardOf(me.id)!;
    wards
      ..ask(there, yerin)
      ..ask(there, yujin, isInvited: false);
    var mine = dataOf(await api.getAll()).wards.single;
    expect([for (final it in mine.requests) it.name], ['강예린', '최유진']);
    expect(mine.requests.last.isInvited, isFalse);
    mine = dataOf(await api.acceptRequest(mine.requests.first.id)).ward!;
    expect([for (final it in mine.others) it.name], ['강예린']);
    expect(dataOf(await api.declineRequest(mine.requests.single.id)), isTrue);
    expect(dataOf(await api.getAll()).wards.single.requests, isEmpty);
    expect(
      wards.answer(yujin.id, 'GET', ['wards', 'mine'], const {}, const {}).$2,
      containsPair('requests', [containsPair('declined', true)]),
    );

    final member = mine.others.single;
    mine = dataOf(await api.setUploader(member.id, isUploader: true)).ward!;
    expect(mine.others.single.isUploader, isTrue);
    mine = dataOf(await api.saveRules(asksFirst: false, isOpenToUploads: true))
        .ward!;
    expect((mine.asksFirst, mine.isOpenToUploads), (false, true));

    final invite = dataOf(await api.getInvite());
    expect(invite.code, hasLength(WardInvite.codeLength));
    expect(invite.url, startsWith('https://www.dutyit.net/w/'));
    expect(invite.expiresAt, dutyTime('2026-12-15 12:00'));
    expect(dataOf(await api.renewInvite()).code, isNot(invite.code));

    expect(dataOf(await api.befriend(member.id)), isNull);
    expect(
      dataOf(await api.getAll()).wards.single.others.single.friendRequestId,
      isNotNull,
    );
    expect(dataOf(await api.removeMember(member.id)), isTrue);
    expect(dataOf(await api.leave()), isTrue);
    expect(dataOf(await api.getAll()).wards, isEmpty);
    expect(wards.all, isEmpty);
    expect(strangers, isEmpty);
  });

  test('coming in by an invitation', () async {
    final ward = wards.open(yerin, asksFirst: false);
    wards.upload(ward, yerin, '2026-12', {
      '강예린': 'D D O',
      '김하린': 'E - N O',
      '최유진': 'O O O',
    });
    final api = await signIn(me);
    final found = dataOf(await api.find(ward.code.toLowerCase()));
    expect(
      (found.hospital, found.name, found.memberCount, found.isMine),
      ('가나대학교병원', '72병동', 1, false),
    );
    expect(dataOf(await api.open(found.token)).name, '72병동');

    final nobody = dataOf(await api.findName(found.token, '김하늘'));
    expect(nobody.isFound, isFalse);
    expect(dataOf(await api.findName(found.token, '강예린')).isTaken, isTrue);
    final name = dataOf(await api.findName(found.token, '김하린'));
    expect((name.isFound, name.isTaken, name.days), (true, false, 3));
    expect(name.months.single.month, december);

    final mine = dataOf(
      await api.join(
        found.token,
        name: '김하린',
        visibility: WardVisibility.today,
      ),
    ).ward!;
    expect((mine.me.isInRoster, mine.me.isOwner), (true, false));
    expect(mine.me.visibility, WardVisibility.today);
    expect(mine.waitingNames, ['최○진']);
    expect(mine.months, [december]);
    expect(me.duties, {
      '2026-12-01': 'E',
      '2026-12-03': 'N',
      '2026-12-04': 'O',
    });

    final changed = dataOf(
      await api.saveMembership(
        visibility: WardVisibility.all,
        hearsOfRosters: false,
      ),
    ).ward!.me;
    expect(
      (changed.visibility, changed.hearsOfRosters),
      (WardVisibility.all, false),
    );
    expect(statusOf(await api.saveMyName('강예린')), 409);
    expect(statusOf(await api.saveMyName('김하늘')), 404);
    expect(
      dataOf(await api.saveMyName('김하늘', evenIfMissing: true)).ward!.me.name,
      '김하늘',
    );
    expect(dataOf(await api.saveMyName('김하린')).ward!.me.name, '김하린');
    expect(
      statusOf(await api.saveRules(asksFirst: true, isOpenToUploads: true)),
      403,
    );
    expect(dataOf(await api.leave()), isTrue);
    expect(strangers, isEmpty);
  });

  test('asking to be let in', () async {
    final ward = wards.open(yerin);
    final api = await signIn(me);
    final invited = dataOf(
      await api.join(
        ward.token,
        name: '김하린',
        visibility: WardVisibility.joinedMonth,
      ),
    );
    expect(invited.ward, isNull);
    expect(invited.application!.ownerName, '강예린');
    expect(dataOf(await api.dropApplication(invited.application!.id)), isTrue);
    expect(dataOf(await api.getAll()).applications, isEmpty);

    await api.join(
      ward.token,
      name: '김하린',
      visibility: WardVisibility.joinedMonth,
    );
    ward.requests.single.isDeclined = true;
    expect(dataOf(await api.getAll()).applications.single.isDeclined, isTrue);
  });

  test('rosters', () async {
    final ward = wards.open(yerin, isOpenToUploads: false);
    wards.enter(ward, me);
    final api = await signIn(me);
    final sheet = WardSheet(
      month: december,
      types: const [
        DutyType(
          id: 'ab12cd34',
          letter: 'M',
          name: '중간',
          kind: DutyKind.day,
          startMinute: 600,
          endMinute: 1140,
        ),
      ],
      rows: const [
        (name: '강예린', duties: ['D', 'E']),
        (name: '임은아', duties: [null, 'V']),
        (name: '김하린', duties: ['ab12cd34', 'O', 'N']),
      ],
    );
    expect(statusOf(await api.saveRoster(sheet)), 403);
    ward.isOpenToUploads = true;
    me.duties['2026-12-02'] = 'D';
    final saved = dataOf(await api.saveRoster(sheet));
    expect((saved.month, saved.uploaderName), (december, '김하린'));
    expect(saved.uploadedAt, dutyTime('2026-12-08 12:00'));
    expect(
      [for (final person in saved.people) (person.name, person.hasJoined)],
      [('김하린', true), ('강예린', true), ('임○아', false)],
    );
    // Mine is what my calendar has, and the roster says otherwise on a day.
    final mine = saved.people.first.roster;
    expect(mine.typeOn(dutyDate('2026-12-01'))!.name, '중간');
    expect(mine.typeOn(dutyDate('2026-12-02'))!.letter, 'D');
    expect(saved.differences, {dutyDate('2026-12-02'): 'O'});
    // Nobody learns which leave somebody has.
    final waiting = saved.people.last.roster;
    expect(waiting.typeOn(dutyDate('2026-12-02'))!.name, '휴가');

    expect(dataOf(await api.getRoster(december)).isUploaded, isTrue);
    final january = dataOf(await api.getRoster(dutyDate('2027-01-01')));
    expect((january.isUploaded, january.people.length), (false, 2));
    expect(dataOf(await api.deleteRoster(december)), isTrue);
    expect(dataOf(await api.getRoster(december)).isUploaded, isFalse);
    expect(me.duties, {'2026-12-02': 'D'});

    wards.isReady = false;
    expect(statusOf(await api.saveRoster(sheet)), 503);
    expect(strangers, isEmpty);
  });

  test('says which of several wards it is about', () async {
    final first = wards.open(yerin);
    final second = wards.open(me, name: '중환자실');
    wards
      ..enter(first, me)
      ..upload(first, yerin, '2026-12', {'김하린': 'D O - D', '강예린': 'D D D D'})
      ..upload(second, me, '2026-12', {'김하린': '- N N O'});
    final api = await signIn(me);
    final mine = dataOf(await api.getAll()).wards;
    // The one I came into first is first.
    expect([for (final ward in mine) ward.name], ['중환자실', '72병동']);
    final icu = api.of(mine.first.me.id);
    final ward = api.of(mine.last.me.id);
    expect(
      dataOf(await ward.saveMyName('김하늘', evenIfMissing: true)).ward!.name,
      '72병동',
    );
    expect(second.memberOf(me.id)!.name, '김하린');
    await ward.saveMyName('김하린');
    expect(
      statusOf(await ward.saveRules(asksFirst: true, isOpenToUploads: true)),
      403,
    );
    await icu.saveRules(asksFirst: false, isOpenToUploads: false);
    expect((second.asksFirst, first.asksFirst), (false, true));
    expect(
      dataOf(await icu.getInvite()).code,
      isNot(dataOf(await ward.getInvite()).code),
    );

    // Work on one ward goes before a day off on the other.
    expect(me.duties, {
      '2026-12-01': 'D',
      '2026-12-02': 'N',
      '2026-12-03': 'N',
      '2026-12-04': 'D',
    });
    final there = dataOf(await ward.getRoster(december)).people.first;
    expect(there.elsewhere, {dutyDate('2026-12-02'), dutyDate('2026-12-03')});
    final here = dataOf(await icu.getRoster(december)).people.first;
    expect(here.elsewhere, {dutyDate('2026-12-01'), dutyDate('2026-12-04')});
    expect(dataOf(await ward.leave()), isTrue);
    expect(dataOf(await api.getAll()).wards.single.name, '중환자실');
  });

  test('somebody without an account may look at an invitation', () async {
    final ward = wards.open(yerin);
    final api = await signIn(null);
    expect(dataOf(await api.open(ward.token)).memberCount, 1);
    expect(dataOf(await api.find(ward.code)).name, '72병동');
    expect(statusOf(await api.find('ABCDEF')), 404);
    expect(strangers, hasLength(3));

    // The rest stays on the phone rather than being asked for in vain.
    strangers.clear();
    expect(await api.getAll(), isA<RequestFail>());
    expect(
      await api.join(ward.token, name: '김하린', visibility: WardVisibility.today),
      isA<RequestFail>(),
    );
    expect(strangers, isEmpty);
  });
}
