import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/fake_ward_server.dart';
import '../../../helpers/friend_phone.dart';
import '../../../helpers/memory_box.dart';

/// My phone. 강예린 looks after the ward I am in with 박지수, and 임은아 has a
/// line in its roster without having come in.
class _Phone extends FriendPhone {
  _Phone({super.storage, bool isIn = true, bool isMine = false})
    : super(myName: '김하린') {
    yerin = server.add('강예린');
    jisu = server.add('박지수');
    wards = server.wards!;
    there = wards.open(isMine ? me : yerin, asksFirst: false);
    if (isMine) {
      wards.enter(there, yerin);
    } else if (isIn) {
      wards.enter(there, me);
    }
    wards
      ..enter(there, jisu)
      ..upload(there, yerin, '2026-12', {
        '강예린': 'D D D O O E E E',
        '박지수': 'E E O O D D D N',
        '김하린': 'N N O O D D O D',
        '임은아': 'O D D N N O O O',
      });
  }

  late final FakePerson yerin, jisu;
  late final FakeWardServer wards;
  late final FakeWard there;

  WardKeeper get keeper => service.ward;
  Ward get ward => keeper.ward!;
  WardMember member(String name) =>
      ward.members.firstWhere((member) => member.name == name);

  Iterable<String> get names => ward.members.map((member) => member.name);

  /// What went to the server about wards besides questions.
  Iterable<String> get told =>
      line.told.where((line) => line.contains('/v1/ward'));
}

final _december = dutyDate('2026-12-01');
final _january = dutyDate('2027-01-01');

void _on(
  String what,
  Future<void> Function(_Phone phone, WidgetTester tester) body, {
  bool isIn = true,
  bool isMine = false,
}) => testWidgets(what, (tester) async {
  final phone = _Phone(isIn: isIn, isMine: isMine);
  await body(phone, tester);
  phone.service.onClose();
  await tester.pump(const Duration(seconds: 10));
});

void main() {
  _on('brings in the ward with the rosters around today', (phone, _) async {
    phone.wards.upload(phone.there, phone.yerin, '2027-01', {'김하린': 'D E'});
    await phone.open();
    expect(phone.keeper.isOffered.value, isTrue);
    expect(phone.keeper.isBehind.value, isFalse);
    expect((phone.ward.hospital, phone.ward.name), ('가나대학교병원', '72병동'));
    expect(phone.names, ['강예린', '김하린', '박지수']);
    expect(phone.ward.owner!.name, '강예린');
    expect(phone.keeper.rosters.value.keys, [_december, _january]);
    final december = phone.keeper.rosters.value[_december]!;
    expect(
      [for (final person in december.people) person.name],
      ['김하린', '강예린', '박지수', '임○아'],
    );
    expect(phone.line.asked.where((line) => line.contains('rosters')), [
      'GET /v1/ward/rosters/2026-12',
      'GET /v1/ward/rosters/2027-01',
    ]);
  });

  testWidgets('a server without wards has none on the screen', (_) async {
    final storage = MemoryStorage();
    final old = _Phone(storage: storage)..server.wards = null;
    await old.open();
    expect(old.keeper.isOffered.value, isFalse);
    expect(old.keeper.mine.value, isNull);
    expect(old.service.isOffered.value, isTrue, reason: 'friends it has');
    old.service.onClose();

    // Nor at the next start, until it answers.
    final next = _Phone(storage: storage)..line.holdsBack = Completer();
    await next.open();
    expect(next.keeper.isOffered.value, isFalse);
    next.line.holdsBack!.complete();
    await settle();
    expect(next.keeper.isOffered.value, isTrue);
    expect(next.ward.name, '72병동');
    next.service.onClose();
  });

  testWidgets('has it without the server, for the same account', (_) async {
    final storage = MemoryStorage();
    final first = _Phone(storage: storage);
    first.yerin.duties['2026-12-08'] = 'V';
    await first.open();
    first.service.onClose();

    final away = _Phone(storage: storage)..line.trouble = 0;
    await away.open();
    expect(away.names, ['강예린', '김하린', '박지수']);
    final yerin = away.keeper.rosters.value[_december]!.people[1];
    expect(yerin.roster.typeOn(dutyDate('2026-12-08'))!.name, '휴가');
    expect(away.keeper.isBehind.value, isTrue);
    away.service.onClose();

    final other = _Phone(storage: storage)
      ..uid = 'B'
      ..line.trouble = 0;
    await other.open();
    expect(other.keeper.mine.value, isNull);
    expect(storage.saved.containsKey('ward'), isFalse);
    other.service.onClose();
  });

  _on('knows whose it is before friends answered', (phone, _) async {
    phone.line
      ..trouble = 500
      ..troubledAt = 'GET /v1/friends';
    await phone.open();
    expect(phone.ward.name, '72병동');
    expect(phone.storage.saved['owner'], 'A');
  });

  _on('goes with the account', (phone, _) async {
    await phone.open();
    phone
      ..line.me = null
      ..signIn(null);
    await settle();
    expect(phone.keeper.mine.value, isNull);
    expect(phone.keeper.rosters.value, isEmpty);
    phone
      ..line.me = phone.jisu
      ..signIn('B');
    await settle();
    expect(phone.ward.me.name, '박지수');
  });

  _on('an answer to somebody else is not mine', (phone, _) async {
    phone.line.holdsBack = Completer();
    await phone.open();
    phone
      ..line.me = null
      ..signIn(null)
      ..line.holdsBack!.complete();
    await settle();
    expect(phone.keeper.mine.value, isNull);
  });

  _on('reads another month once it is looked at', (phone, _) async {
    phone.wards.upload(phone.there, phone.yerin, '2026-11', {'김하린': 'D E'});
    await phone.open();
    final november = dutyDate('2026-11-01');
    expect(phone.keeper.rosters.value[november], isNull);
    await phone.keeper.loadMonth(dutyDate('2026-11-17'));
    expect(phone.keeper.rosters.value[november]!.isUploaded, isTrue);
    phone.line.asked.clear();
    await phone.keeper.loadMonth(november);
    expect(phone.line.asked, isEmpty);

    // It is as old as the rest afterwards, and comes anew with it.
    await phone.service.refresh();
    expect(phone.line.asked, contains('GET /v1/ward/rosters/2026-11'));
  });

  _on('a month that did not come is asked for again', (phone, _) async {
    await phone.open();
    phone.line.trouble = 0;
    await phone.keeper.loadMonth(_january);
    expect(phone.keeper.rosters.value[_january], isNull);
    phone.line.trouble = null;
    await phone.keeper.loadMonth(_january);
    expect(phone.keeper.rosters.value[_january]!.isUploaded, isFalse);
  });

  _on('the one who looks after it sets the rules', (phone, _) async {
    await phone.open();
    final saved = phone.keeper.saveRules(asksFirst: true);
    expect(phone.ward.asksFirst, isTrue, reason: 'before the server knows');
    expect(await saved, isA<RequestSuccess<MyWard>>());
    expect(phone.there.asksFirst, isTrue);
    expect(phone.there.isOpenToUploads, isTrue);

    phone.line.trouble = 500;
    final refused = phone.keeper.saveRules(isOpenToUploads: false);
    expect(phone.ward.isOpenToUploads, isFalse);
    expect(await refused, isA<RequestFail>());
    expect(phone.ward.isOpenToUploads, isTrue);
    phone.line.trouble = null;

    await phone.keeper.setUploader(phone.member('박지수'), isUploader: true);
    expect(phone.there.memberOf(phone.jisu.id)!.isUploader, isTrue);
    await phone.keeper.saveMembership(visibility: WardVisibility.all);
    expect(phone.ward.me.visibility, WardVisibility.all);
    expect(phone.ward.me.hearsOfRosters, isTrue);
  }, isMine: true);

  _on('learns that the ward has gone on without me', (phone, _) async {
    await phone.open();
    phone.there.members.removeWhere((it) => it.person == phone.me);
    final result = await phone.keeper.saveMembership(hearsOfRosters: false);
    expect(result, isA<RequestFail>());
    await settle();
    expect(phone.keeper.ward, isNull);
    expect(phone.keeper.rosters.value, isEmpty);
  });

  _on('lets people in, and turns them down', (phone, _) async {
    final eunah = phone.server.add('임은아');
    final minji = phone.server.add('정민지');
    phone.wards
      ..ask(phone.there, eunah)
      ..ask(phone.there, minji, isInvited: false);
    await phone.open();
    final [first, second] = phone.ward.requests;
    expect((first.isInRoster, first.isInvited), (true, true));
    expect((second.isInRoster, second.isInvited), (false, false));

    final accepted = phone.keeper.accept(first);
    expect(phone.ward.requests.single.name, '정민지');
    await accepted;
    expect(phone.names, contains('임은아'));
    expect(
      phone.keeper.rosters.value[_december]!.people.map((it) => it.name),
      contains('임은아'),
    );
    expect(eunah.duties['2026-12-04'], 'N', reason: 'as the roster says');

    await phone.keeper.decline(second);
    expect(phone.ward.requests, isEmpty);
    expect(phone.names, isNot(contains('정민지')));
  }, isMine: true);

  _on('puts somebody out once it stays that way', (phone, tester) async {
    await phone.open();
    phone.keeper.remove(phone.member('박지수'));
    expect(phone.names, ['김하린', '강예린']);
    expect(phone.told, isEmpty);
    phone.service.undo.undo();
    expect(phone.names, ['김하린', '강예린', '박지수']);
    await tester.pump(const Duration(seconds: 7));
    expect(phone.told, isEmpty);

    phone.keeper.remove(phone.member('박지수'));
    // What comes in meanwhile does not bring them back.
    await phone.service.refresh();
    expect(phone.names, ['김하린', '강예린']);
    await tester.pump(const Duration(seconds: 7));
    await settle();
    expect(phone.there.memberOf(phone.jisu.id), isNull);
    expect(phone.names, ['김하린', '강예린']);
    expect(phone.ward.waitingNames, ['박○수', '임○아']);
  }, isMine: true);

  _on('brings them back when the server says no', (phone, tester) async {
    await phone.open();
    phone.keeper.remove(phone.member('박지수'));
    phone.line.trouble = 500;
    await tester.pump(const Duration(seconds: 7));
    await settle();
    expect(phone.names, contains('박지수'));
  }, isMine: true);

  _on('leaves, and hands the ward over', (phone, _) async {
    await phone.open();
    expect(await phone.keeper.leave(), isA<RequestFail>());
    expect(phone.names, hasLength(3));
    await phone.keeper.leave(successor: phone.member('강예린'));
    expect(phone.keeper.mine.value!.ward, isNull);
    expect(phone.keeper.rosters.value, isEmpty);
    expect(phone.there.owner.person, phone.yerin);
    expect(phone.me.duties, isNotEmpty, reason: 'the calendar is mine');
  }, isMine: true);

  _on('makes friends in the ward', (phone, _) async {
    await phone.open();
    final asked = await phone.keeper.befriend(phone.member('강예린'));
    expect((asked as RequestSuccess<int?>).data, isNull);
    expect(phone.member('강예린').friendRequestId, isNotNull);
    expect(phone.service.book.value.requests.sent.single.name, '강예린');

    phone.server.request(phone.jisu, phone.me);
    final made = await phone.keeper.befriend(phone.member('박지수'));
    expect((made as RequestSuccess<int?>).data, isNotNull);
    expect(phone.member('박지수').friendId, made.data);
    expect(phone.service.book.value.friends.single.name, '박지수');
  });

  _on('opens a ward', (phone, _) async {
    await phone.open();
    expect(phone.keeper.mine.value!.ward, isNull);
    expect(phone.keeper.rosters.value, isEmpty);
    Future<RequestResult<MyWard>> create(String name) => phone.keeper.create(
      hospital: '가나대학교병원',
      name: name,
      myName: '김하린',
      visibility: WardVisibility.today,
      asksFirst: true,
      isOpenToUploads: false,
    );
    // There is one by that name. That is not mine to know.
    expect(await create('72병동'), isA<RequestSuccess<MyWard>>());
    await settle();
    expect((phone.ward.name, phone.ward.me.isOwner), ('72병동', true));
    expect(phone.ward.members, hasLength(1));

    final invite = await phone.keeper.loadInvite();
    final code = (invite as RequestSuccess<WardInvite>).data.code;
    expect(phone.keeper.invite.value!.code, code);
    await phone.keeper.renewInvite();
    expect(phone.keeper.invite.value!.code, isNot(code));
  }, isIn: false);

  _on('comes in with an invitation', (phone, _) async {
    await phone.open();
    final found = await phone.service.api.ward.find(phone.there.code);
    final invited = (found as RequestSuccess<WardPreview>).data;
    await phone.keeper.join(
      invited,
      name: '김하린',
      visibility: WardVisibility.joinedMonth,
    );
    expect(phone.names, ['강예린', '박지수', '김하린']);
    expect(phone.me.duties['2026-12-01'], 'N');
    expect(phone.keeper.rosters.value[_december]!.people.first.name, '김하린');
  }, isIn: false);

  _on('waits to be let in', (phone, _) async {
    phone.there.asksFirst = true;
    await phone.open();
    final found = await phone.service.api.ward.find(phone.there.code);
    await phone.keeper.join(
      (found as RequestSuccess<WardPreview>).data,
      name: '김하린',
      visibility: WardVisibility.joinedMonth,
    );
    expect(phone.keeper.mine.value!.application!.name, '72병동');
    await phone.keeper.dropApplication();
    expect(phone.keeper.mine.value!.application, isNull);
    expect(phone.there.requests, isEmpty);
  }, isIn: false);

  _on('uploads a month and takes it away again', (phone, _) async {
    await phone.open();
    final sheet = WardSheet(
      month: _january,
      types: const [],
      rows: const [
        (name: '김하린', duties: ['D', 'E', 'N']),
        (name: '박지수', duties: ['O', null, 'D']),
      ],
    );
    expect(await phone.keeper.upload(sheet), isA<RequestSuccess<WardRoster>>());
    // Nobody waits for the rest of it.
    await settle();
    expect(phone.ward.hasRosterOf(dutyDate('2027-01-20')), isTrue);
    expect(phone.keeper.rosters.value[_january]!.uploaderName, '김하린');
    expect(phone.me.duties['2027-01-03'], 'N');

    await phone.keeper.deleteRoster(_january);
    expect(phone.ward.hasRosterOf(_january), isFalse);
    expect(phone.keeper.rosters.value[_january]?.isUploaded ?? false, isFalse);
    expect(phone.me.duties['2027-01-03'], isNull);
  });

  _on('remembers the names of the last upload, for this ward only', (
    phone,
    _,
  ) async {
    await phone.open();
    final sheet = WardSheet(
      month: _january,
      types: const [],
      rows: const [
        (name: '김하린', duties: ['D']),
        (name: '박지수', duties: ['O']),
      ],
    );
    phone.line
      ..trouble = 503
      ..troubledAt = 'PUT ';
    await phone.keeper.upload(sheet, names: ['김하린', '', '박지수']);
    expect(phone.keeper.rosterNames, isEmpty, reason: 'it did not go in');
    phone.line.trouble = null;
    await phone.keeper.upload(sheet, names: ['김하린', '', '박지수']);
    await settle();
    expect(phone.keeper.rosterNames, ['김하린', '', '박지수']);

    // The next start of the app still knows them.
    final later = _Phone(storage: phone.storage)..line.trouble = 0;
    await later.open();
    expect(later.keeper.rosterNames, ['김하린', '', '박지수']);
    later.service.onClose();

    await phone.keeper.leave();
    expect(phone.keeper.rosterNames, isEmpty);
  });

  _on('an upload shows even if nothing can be asked after', (phone, _) async {
    await phone.open();
    phone.line
      ..trouble = 0
      ..troubledAt = 'GET ';
    await phone.keeper.upload(
      WardSheet(
        month: _december,
        types: const [],
        rows: const [
          (name: '김하린', duties: ['E']),
        ],
      ),
    );
    final december = phone.keeper.rosters.value[_december]!;
    expect(december.uploaderName, '김하린');
  });

  _on('says where my calendar differs from the roster', (phone, _) async {
    phone.me.duties['2026-12-05'] = 'E';
    phone.me.duties['2026-12-06'] = 'O';
    await phone.open();
    final [first, second] = [dutyDate('2026-12-05'), dutyDate('2026-12-06')];
    phone.store.setDuties({first: 'E', second: 'O'});
    expect(phone.keeper.differencesIn(_december), {first: 'D', second: 'D'});

    // Only what the calendar does not have already.
    phone.store.setDuties({second: 'D'});
    expect(phone.keeper.differencesIn(_december), {first: 'D'});
    final before = phone.keeper.follow([first]);
    expect(before, {first: 'E'});
    expect(phone.store.roster.value.typeOn(first)!.letter, 'D');
    expect(phone.keeper.differencesIn(_december), isEmpty);
    phone.store.setDuties(before);
    expect(phone.keeper.differencesIn(_december), {first: 'D'});
  });

  _on('leaves the days alone that I settled', (phone, _) async {
    phone.wards.upload(phone.there, phone.yerin, '2027-01', {'김하린': 'D E'});
    final [past, today, next] = [
      for (final day in ['2026-12-05', '2026-12-08', '2027-01-02'])
        dutyDate(day),
    ];
    phone.me.duties.addAll({
      '2026-12-05': 'E',
      '2026-12-08': 'O',
      '2027-01-02': 'N',
    });
    await phone.open();
    final keeper = phone.keeper;
    phone.store.setDuties({past: 'E', today: 'O', next: 'N'});
    // What is over is not worth a word.
    expect(keeper.openDifferences, [today, next]);

    keeper.keepOwn([today]);
    expect(keeper.openDifferences, [next]);
    // It still can be looked at.
    expect(keeper.differencesIn(_december).keys, [past, today]);
    expect(keeper.differencesOn([today, next]), {today: 'D', next: 'E'});

    // Another change of mine is none of the roster's.
    phone.store.setDuties({today: 'E'});
    expect(keeper.openDifferences, [next]);

    // The roster says something new.
    phone.wards.upload(phone.there, phone.yerin, '2026-12', {
      '김하린': 'N N O O D D O N',
    });
    await keeper.refresh();
    expect(keeper.openDifferences, [today, next]);
  });

  testWidgets('remembers what I settled, and when it last heard', (_) async {
    final storage = MemoryStorage();
    final first = _Phone(storage: storage);
    first.me.duties['2026-12-08'] = 'O';
    await first.open();
    final today = dutyDate('2026-12-08');
    first.store.setDuties({today: 'O'});
    first.keeper.keepOwn([today]);
    // The phone's own clock, nine hours behind the one on the wall.
    final heard = first.now.subtract(const Duration(hours: 9));
    expect(first.keeper.at, heard);
    first.service.onClose();

    final away = _Phone(storage: storage)..line.trouble = 0;
    await away.open();
    away.store.setDuties({today: 'O'});
    expect(away.keeper.differencesIn(_december), {today: 'D'});
    expect(away.keeper.openDifferences, isEmpty);
    expect(away.keeper.at!.isAtSameMomentAs(heard), isTrue);
    away.service.onClose();
  });

  _on('puts the months of a member together', (phone, _) async {
    phone.wards.upload(phone.there, phone.yerin, '2027-01', {'강예린': 'O E'});
    await phone.open();
    final yerin = phone.keeper.rosterOf(phone.member('강예린').id);
    expect(yerin.typeOn(dutyDate('2026-12-01'))!.letter, 'D');
    expect(yerin.typeOn(dutyDate('2027-01-02'))!.letter, 'E');
    expect(yerin.typeOn(dutyDate('2027-01-03')), isNull);
    expect(phone.keeper.rosterOf(-1).isEmpty, isTrue);
  });
}
