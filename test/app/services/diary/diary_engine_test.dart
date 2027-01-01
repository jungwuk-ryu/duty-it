import 'dart:convert';

import 'package:duty_it/app/core/diary/diary_cipher.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/vault_line.dart';
import '../../../helpers/diary_phone.dart';
import '../../../helpers/fake_diary_server.dart';
import '../../../helpers/own_pictures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeDiaryServer server;
  late DiaryCipher cipher;
  late DiaryPhone phone;
  late DiaryPhone tablet;

  DiaryDay on(int day, [DiaryRole role = DiaryRole.nurse]) =>
      (role: role, day: DateTime.utc(2026, 12, day));

  setUp(() async {
    (server, cipher) = DiaryPhone.account();
    phone = await DiaryPhone.open(server, device: 1, cipher: cipher);
    tablet = await DiaryPhone.open(server, device: 2, cipher: cipher);
  });

  test('the account gets nothing that could be read', () async {
    phone.book.edit(on(18), {'text': '첫 야간', 'mood': 'proud'});
    phone.book.edit(on(17, DiaryRole.student), {'place': '72병동'});
    expect(await phone.sync(), isNull);

    expect(server.count, 2);
    final sent = jsonEncode(phone.line.requests);
    for (final word in ['첫 야간', 'proud', '72병동', 'NURSE', '2026-12']) {
      expect(sent, isNot(contains(word)));
      expect(
        server.bodies.values.map((it) => latin1.decode(base64Decode(it))),
        everyElement(isNot(contains(word))),
      );
    }

    expect(await tablet.sync(), isNull);
    expect(tablet.diary, phone.diary);
    // Both are even, so nothing more goes to and fro.
    phone.line.requests.clear();
    await phone.sync();
    expect(phone.line.requests.single, {
      'vaultId': cipher.vaultId,
      'cursor': '1.2',
      'changes': <dynamic>[],
      'more': false,
    });
  });

  test('without an answer the very same goes once more', () async {
    phone.write(on(18), '첫 야간');
    phone.line.travel = () => Travel.losesAnswer;
    expect(await phone.sync(), DiaryTrouble.unreachable);
    phone.write(on(18), '첫 야간, 무사히');
    phone.write(on(19), '쉬는 날');

    // Even after the app was closed in between.
    await phone.restart();
    phone.line.travel = () => Travel.arrives;
    expect(await phone.sync(), isNull);

    final [first, second, third, ...] = [
      for (final request in phone.line.requests) request['changes'] as List,
    ];
    expect(second, first);
    expect(third, hasLength(2));
    expect(phone.met, isEmpty);
    await tablet.sync();
    expect(tablet.textOf(on(18)), '첫 야간, 무사히');
    expect(tablet.textOf(on(19)), '쉬는 날');
  });

  test('what both wrote on one day stands together, and is told of', () async {
    phone.write(on(18), '아침에 폰에서');
    tablet
      ..write(on(18), '밤에 태블릿에서')
      ..write(on(19), '태블릿에서만');
    await phone.sync();
    await tablet.sync();
    await phone.sync();

    expect(phone.textOf(on(18)), '아침에 폰에서\n밤에 태블릿에서');
    expect(tablet.diary, phone.diary);
    // Only where it was put together there is something to put in order.
    expect(phone.met, isEmpty);
    expect(tablet.met.single.joined, {on(18)});
    expect(tablet.met.single.photos, isEmpty);
  });

  test(
    'a page taken out is gone everywhere, unless somebody wrote on',
    () async {
      phone
        ..write(on(17), '하루')
        ..write(on(18), '이틀')
        ..write(on(19), '사흘');
      await phone.sync();
      await tablet.sync();

      phone
        ..write(on(17), null)
        ..write(on(18), null);
      tablet.write(on(18), '이틀\n더 쓴 줄');
      await phone.sync();
      await tablet.sync();
      await phone.sync();

      for (final each in [phone, tablet]) {
        expect(each.textOf(on(17)), isNull);
        expect(each.textOf(on(18)), '이틀\n더 쓴 줄');
        expect(each.textOf(on(19)), '사흘');
      }
      // Written anew, it goes on from there.
      phone.write(on(17), '다시');
      await phone.sync();
      await tablet.sync();
      expect(tablet.textOf(on(17)), '다시');
      expect([...phone.met, ...tablet.met], isEmpty);
    },
  );

  test('one that never left the phone leaves nothing behind', () async {
    phone.write(on(18), '썼다가');
    phone.write(on(18), null);
    await phone.sync();
    expect(phone.ledger.marked, isEmpty);
    expect(phone.line.requests.single['changes'], isEmpty);

    // Taken out while it was on its way, it has to go from there too.
    phone.write(on(18), '썼다가');
    phone.line.whileWaiting = () {
      phone.line.whileWaiting = null;
      phone.write(on(18), null);
    };
    await phone.sync();
    expect(server.count, 0);
    await tablet.sync();
    expect(tablet.diary, isEmpty);
  });

  test('sends no more than a hundred at once', () async {
    for (var i = 0; i < 230; i++) {
      phone.write((
        role: DiaryRole.nurse,
        day: DateTime.utc(2026).add(Duration(days: i)),
      ), '$i번째 날');
    }
    expect(await phone.sync(), isNull);
    expect(
      [
        for (final request in phone.line.requests)
          ((request['changes'] as List).length, request['more']),
      ],
      [(100, true), (100, true), (30, false)],
    );
    expect(await tablet.sync(), isNull);
    expect(tablet.diary, hasLength(230));
  });

  test('a page too long stays here until it is shorter', () async {
    phone
      ..write(on(18), '가' * 30000)
      ..write(on(19), '짧은 글');
    expect(await phone.sync(), isNull);
    expect(server.count, 1);
    expect(phone.engine.refusalOf(on(18)), contains('너무 길어요'));
    expect(phone.engine.refusalOf(on(19)), isNull);

    phone.write(on(18), '짧게');
    expect(phone.engine.refusalOf(on(18)), isNull);
    expect(await phone.sync(), isNull);
    expect(server.count, 2);
  });

  test('leaves alone what a later version of the app wrote', () async {
    // The way another version might lock it.
    final id = cipher.idOf(on(18));
    server.answer(
      2,
      'POST',
      '/v1/diary/sync',
      body: {
        'vaultId': cipher.vaultId,
        'cursor': null,
        'changes': [
          {
            'id': id,
            'baseVersion': 0,
            'body': base64Encode([1, ...List.filled(40, 7)]),
            'photoHash': null,
          },
        ],
        'more': false,
      },
    );
    phone
      ..write(on(18), '여기서 쓴 글')
      ..write(on(19), '다른 날');
    expect(await phone.sync(), isNull);
    expect(phone.engine.isUnreadable(on(18)), isTrue);
    expect(phone.textOf(on(18)), '여기서 쓴 글');
    phone.write(on(18), '여기서 더 쓴 글');
    await phone.sync();
    expect(server.bodies[id], base64Encode([1, ...List.filled(40, 7)]));
    expect(server.count, 2);

    // The next version of the app can read it.
    server.answer(
      2,
      'POST',
      '/v1/diary/sync',
      body: {
        'vaultId': cipher.vaultId,
        'cursor': '1.2',
        'changes': [
          {
            'id': id,
            'baseVersion': 1,
            'body': base64Encode(
              cipher.lockPage(
                DiaryPage.fromValue({
                  'role': 'NURSE',
                  'date': '2026-12-18',
                  'text': '새 앱에서 쓴 글',
                  'sky': ['clear', 'cold'],
                })!,
              ),
            ),
            'photoHash': null,
          },
        ],
        'more': false,
      },
    );
    phone.appVersion = '2';
    await phone.restart();
    expect(await phone.sync(), isNull);
    expect(phone.engine.isUnreadable(on(18)), isFalse);
    expect(phone.textOf(on(18)), '새 앱에서 쓴 글\n여기서 더 쓴 글');
    // What this version does not know stays on the page.
    expect(phone.book.find(on(18))!.value['sky'], ['clear', 'cold']);
    await tablet.sync();
    expect(tablet.diary, phone.diary);
  });

  test('a page the account does not take waits until it is edited', () async {
    phone.write(on(18), '글');
    server.mostPhotos = 0;
    await phone.putPhoto(on(18), ownPicture(0x336699));
    phone.write(on(19), '다른 날');
    expect(await phone.sync(), isNull);
    expect(server.count, 1);
    expect(phone.engine.refusalOf(on(18)), '사진을 더 보관할 수 없어요.');

    // It is not asked for each time.
    phone.line.asked.clear();
    await phone.sync();
    expect(phone.line.asked, ['POST /v1/diary/sync']);

    // Closed and opened again, it tries anew.
    server.mostPhotos = 1000;
    await phone.restart();
    expect(await phone.sync(), isNull);
    expect(server.count, 2);
  });

  group('photos', () {
    final file = ownPicture(0x336699);
    final other = ownPicture(0xcc3333);

    test('are locked like everything else, and sent once', () async {
      final hash = await phone.putPhoto(on(18), file);
      await phone.sync();
      final MapEntry(key: name, value: envelope) = server.photos.entries.single;
      expect(name, isNot(hash));
      expect(jsonEncode(phone.line.requests), isNot(contains(hash)));
      expect(await cipher.openPhoto(envelope), file);

      phone.write(on(18), '글만 더');
      await phone.sync();
      expect(
        phone.line.asked.where((it) => it.startsWith('PUT')),
        hasLength(1),
      );

      await tablet.sync();
      expect(tablet.files.files[hash], file);
      tablet.write(on(18), '글만 더, 태블릿에서');
      await tablet.sync();
      expect(tablet.line.asked.where((it) => it.startsWith('PUT')), isEmpty);
      // Nothing is asked for that is here.
      tablet.line.asked.clear();
      await tablet.restart();
      await tablet.sync();
      expect(tablet.line.asked, ['POST /v1/diary/sync']);
    });

    test('go up once more where the account has dropped them', () async {
      await phone.putPhoto(on(18), file);
      phone.line.travel = () => phone.line.asked.last.startsWith('PUT')
          ? Travel.arrives
          : Travel.losesRequest;
      expect(await phone.sync(), DiaryTrouble.unreachable);
      final name = server.photos.keys.single;
      server.photos.clear();

      phone.line.travel = () => Travel.arrives;
      expect(await phone.sync(), isNull);
      // The same envelope: it must not be there twice.
      expect(server.photos.keys, [name]);
      expect(server.count, 1);
    });

    test('are taken off where nobody has them any more', () async {
      await phone.putPhoto(on(18), file);
      phone.write(on(18), '사진과 함께');
      phone.files.files.clear();
      expect(await phone.sync(), isNull);
      expect(phone.book.find(on(18))!.photo, isNull);
      expect(phone.textOf(on(18)), '사진과 함께');
      expect(server.count, 1);
    });

    test('of two the person chooses one', () async {
      final mine = await tablet.putPhoto(on(18), other);
      final theirs = await phone.putPhoto(on(18), file);
      await phone.sync();
      await tablet.sync();
      expect(tablet.met.single.photos, {on(18)});
      expect(tablet.book.find(on(18))!.photo, theirs);
      expect(tablet.book.otherPhotos.value, {on(18): mine});

      // It can wait, and is not forgotten meanwhile.
      await tablet.restart();
      expect(tablet.book.otherPhotos.value, {on(18): mine});
      expect(tablet.files.files.keys, containsAll([mine, theirs]));

      tablet.book.choosePhoto(on(18), takesOther: true);
      expect(tablet.book.otherPhotos.value, isEmpty);
      await tablet.sync();
      await phone.sync();
      expect(phone.book.find(on(18))!.photo, mine);
      expect(phone.files.files[mine], other);
      expect(tablet.met, hasLength(1));
    });

    test('nobody can put one in the place of another', () async {
      await phone.putPhoto(on(18), file);
      await phone.sync();
      final name = server.photos.keys.single;
      server.photos[name] = await cipher.lockPhoto(
        other,
        nonce: cipher.newPhotoNonce(),
      );
      expect(await tablet.sync(), isNull);
      expect(tablet.files.files, isEmpty);
      // Neither one that belongs to another diary.
      final stranger = DiaryPhone.account(seed: 7).$2;
      server.photos[name] = await stranger.lockPhoto(
        file,
        nonce: stranger.newPhotoNonce(),
      );
      await tablet.restart();
      expect(await tablet.sync(), isNull);
      expect(tablet.files.files, isEmpty);
    });

    test('a full phone still gets the pages', () async {
      await phone.putPhoto(on(18), file);
      await phone.sync();
      tablet.files.isFull = true;
      expect(await tablet.sync(), DiaryTrouble.full);
      expect(tablet.diary, phone.diary);
      tablet.files.isFull = false;
      await tablet.sync();
      expect(tablet.files.files, hasLength(1));
    });
  });

  test('nobody can put one page in the place of another', () async {
    phone
      ..write(on(18), '열여덟')
      ..write(on(19), '열아홉');
    await phone.sync();
    // The server swaps them.
    final [a, b] = server.bodies.values.toList();
    expect(cipher.openPage(cipher.idOf(on(19)), base64Decode(a)), isNull);
    expect(cipher.openPage(cipher.idOf(on(18)), base64Decode(b)), isNull);
  });

  test('stops where it is once it is told to', () async {
    phone.write(on(18), '글');
    phone.line.whileWaiting = phone.engine.stop;
    expect(await phone.sync(), DiaryTrouble.signedOut);
    expect(phone.ledger.waiting, hasLength(1));
    expect(phone.ledger.cursor, isNull);
  });

  test('a diary turned off or locked elsewhere ends the exchange', () async {
    phone.write(on(18), '글');
    server.opened.remove(1);
    expect(await phone.sync(), DiaryTrouble.locked);
    server.vault = null;
    expect(await phone.sync(), DiaryTrouble.changed);
    // The page is still here, and goes once there is somewhere to go.
    expect(phone.textOf(on(18)), '글');
    expect(phone.ledger.waiting, hasLength(1));
  });

  test('forgets everything about an account but the pages', () async {
    await phone.putPhoto(on(18), ownPicture(0x336699));
    await phone.sync();
    phone.write(on(19), null);
    phone.ledger.forget();
    await phone.restart();
    expect(phone.ledger.vaultId, isNull);
    expect(phone.ledger.owner, isNull);
    expect(phone.ledger.cursor, isNull);
    expect(phone.ledger.marked, isEmpty);
    expect(phone.ledger.photoOf(phone.book.find(on(18))!.photo!), isNull);
    expect(phone.diary, hasLength(1));
  });
}
