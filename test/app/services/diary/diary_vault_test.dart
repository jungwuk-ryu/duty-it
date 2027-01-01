import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:duty_it/app/core/diary/diary_cipher.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/locked_key.dart';
import 'package:duty_it/app/core/diary/recovery_code.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_photos.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/diary_keys.dart';
import '../../../helpers/vault_line.dart';
import '../../../helpers/fake_diary_server.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';
import '../../../helpers/turned_on_diary.dart';

const _password = 'river-cloud-lamp-tiger';

/// A phone with the app open, and all that stays on it when the app is closed.
class _Phone {
  _Phone(
    this.tester,
    FakeDiaryServer server, {
    int device = 1,
    String? uid = 'A',
  }) : line = VaultLine(server, device: device, uid: uid);

  final WidgetTester tester;
  final VaultLine line;
  final safe = FakeSafe();
  final locker = QuickLocker();
  final storage = MemoryStorage();
  final files = MemoryPictures();
  final news = <DiaryNews>[];
  var isOffered = true;
  late DutyStore _store;
  late DiaryBook book;
  late DiaryVault vault;

  Future<void> open() async {
    final settings = LocalBox.open(MemoryStorage());
    await settings.initStorage;
    _store = DutyStore(box: settings)..onInit();
    final box = LocalBox.open(storage);
    book = DiaryBook(
      store: _store,
      box: box,
      photos: DiaryPhotos(files: files),
      now: tester.binding.clock.now,
    )..onInit();
    vault = DiaryVault(
      book: book,
      account: DiaryAccount(
        api: line,
        currentUid: () => line.uid,
        files: line.files,
      ),
      serverKeeps: () => isOffered,
      currentUid: () => line.uid,
      authChanges: line.signIns.stream,
      box: box,
      safe: safe,
      locker: locker,
      appVersion: () async => '1',
      now: tester.binding.clock.now,
      random: Random(1),
    )..onNews = news.add;
    vault.onInit();
    await tester.pump();
    await tester.pump();
  }

  Future<void> close() async {
    await tester.pump(const Duration(milliseconds: 100));
    vault.onClose();
    book.onClose();
    _store.onClose();
  }

  void signIn(String? uid) {
    line.uid = uid;
    line.signIns.add(uid);
  }

  DiaryVaultStatus? get status => vault.status.value;

  void write(DiaryDay at, String? text) => text == null
      ? book.remove(at)
      : book.edit(at, {DiaryQuestion.text.name: text});

  String? textOf(DiaryDay at) => book.find(at)?.answerTo(DiaryQuestion.text);

  Future<DiaryTrouble?> turnOn([String password = _password]) =>
      vault.turnOn(vault.prepare(password));

  Future<DiaryTrouble?> enter(String password) async {
    final (:opening, :trouble) = await vault.tryToOpen(password);
    return opening == null ? trouble : vault.enter(opening);
  }

  Future<void> wait(Duration time) async {
    await tester.pump(time);
    await tester.pump();
  }

  List<String> get posts => [
    for (final each in line.asked)
      if (each == 'POST /v1/diary/sync') each,
  ];
}

DiaryDay _on(int day) =>
    (role: DiaryRole.nurse, day: DateTime.utc(2026, 12, day));

void main() {
  late FakeDiaryServer server;

  setUp(() => server = FakeDiaryServer(hashOf: DiaryPhotos.hashOf));

  void resume(WidgetTester tester, {bool leaves = true}) {
    for (final state in [
      if (leaves) ...[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
      ],
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets('sends nothing before it is turned on, then everything', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone
      ..write(_on(17), '하루')
      ..write(_on(18), '이틀');
    await phone.wait(const Duration(seconds: 5));
    expect(phone.status, DiaryVaultStatus.off);
    expect(phone.line.asked, ['GET /v1/diary/vault']);
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.phone);

    expect(await phone.turnOn(), isNull);
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.open);
    expect(server.count, 2);
    expect(phone.vault.count.value, 2);
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.account);
    final arrived = phone.news.single as DiaryArrived;
    expect(arrived.isNew, isTrue);
    expect(arrived.count, 2);
    expect(arrived.trouble, isNull);
    expect(phone.safe.key!.vaultId, server.vault!['vaultId']);
    await phone.close();
  });

  testWidgets('sends what is written once the hand rests', (tester) async {
    final phone = _Phone(tester, server);
    await phone.open();
    await phone.turnOn();
    await phone.wait(Duration.zero);
    phone.line.asked.clear();
    for (final text in ['오', '오늘', '오늘은']) {
      phone.write(_on(18), text);
      await phone.wait(const Duration(milliseconds: 300));
    }
    expect(phone.posts, isEmpty);
    await phone.wait(const Duration(seconds: 1));
    expect(phone.posts, hasLength(1));
    expect(server.count, 1);

    // The last letters go when the app is left.
    phone.write(_on(18), '오늘은 여기까지');
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await phone.wait(Duration.zero);
    expect(phone.posts, hasLength(2));
    resume(tester, leaves: false);
    await phone.close();
  });

  testWidgets('opens on another phone with the password alone', (tester) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone
      ..write(_on(17), '하루')
      ..write(_on(18), '폰에서');
    await phone.turnOn();
    await phone.wait(Duration.zero);

    final tablet = _Phone(tester, server, device: 2);
    await tablet.open();
    expect(tablet.status, DiaryVaultStatus.closed);
    expect(tablet.vault.count.value, 2);
    tablet
      ..write(_on(18), '태블릿에서')
      ..write(_on(19), '사흘');
    expect(tablet.vault.placeOf(_on(19)), DiaryPlace.closed);
    await tablet.wait(const Duration(seconds: 5));
    expect(tablet.posts, isEmpty);

    expect(
      await tablet.enter('river-cloud-lamp-tigre'),
      DiaryTrouble.wrongSecret,
    );
    expect(tablet.status, DiaryVaultStatus.closed);
    expect(server.isOpenOn(2), isFalse);

    expect(await tablet.enter(_password), isNull);
    await tablet.wait(Duration.zero);
    expect(tablet.status, DiaryVaultStatus.open);
    expect(tablet.textOf(_on(17)), '하루');
    expect(tablet.textOf(_on(18)), '폰에서\n태블릿에서');
    expect(server.count, 3);
    final arrived = tablet.news.single as DiaryArrived;
    expect(arrived.isNew, isFalse);
    expect(arrived.count, 2);
    expect(arrived.met.joined, {_on(18)});

    // From now on it opens by itself.
    await tablet.close();
    await tablet.open();
    expect(tablet.status, DiaryVaultStatus.open);
    phone.write(_on(20), '나흘');
    await phone.wait(const Duration(seconds: 2));
    await tablet.vault.refresh();
    expect(tablet.textOf(_on(20)), '나흘');
    await phone.close();
    await tablet.close();
  });

  testWidgets('a forgotten password gives way to the recovery code', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    final start = phone.vault.prepare(_password);
    expect(await phone.vault.turnOn(start), isNull);
    await phone.wait(Duration.zero);
    final keys = server.vault!;

    final tablet = _Phone(tester, server, device: 2);
    await tablet.open();
    final wrong = await tablet.vault.tryToOpen(
      RecoveryCode.make(Random(3)),
      way: DiarySecret.recovery,
    );
    expect(wrong.trouble, DiaryTrouble.wrongSecret);
    // It opens nothing where the password goes either.
    expect(
      (await tablet.vault.tryToOpen(start.code)).trouble,
      DiaryTrouble.wrongSecret,
    );

    final (:opening, :trouble) = await tablet.vault.tryToOpen(
      start.code,
      way: DiarySecret.recovery,
    );
    expect(trouble, isNull);
    // So far nothing has happened.
    expect(tablet.status, DiaryVaultStatus.closed);
    expect(server.isOpenOn(2), isFalse);
    expect(
      await tablet.vault.enter(opening!, password: 'another-one-entirely'),
      isNull,
    );
    await tablet.wait(Duration.zero);
    expect(tablet.textOf(_on(18)), '글');
    expect(server.keyVersion, 2);
    expect(server.vault!['recoveryKey'], keys['recoveryKey']);
    // The phone that was open stays so.
    phone.write(_on(19), '더');
    await phone.wait(const Duration(seconds: 2));
    expect(server.count, 2);

    final third = _Phone(tester, server, device: 3);
    await third.open();
    expect(await third.enter(_password), DiaryTrouble.wrongSecret);
    expect(await third.enter('another-one-entirely'), isNull);
    for (final each in [phone, tablet, third]) {
      await each.close();
    }
  });

  testWidgets('an open phone changes the password and the code', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    await phone.turnOn();
    await phone.wait(Duration.zero);
    expect(
      await phone.vault.changeKeys(password: 'brand-new-password'),
      isNull,
    );
    final code = RecoveryCode.make();
    // Another phone is quicker by one step.
    var isFirst = true;
    phone.line.whileWaiting = () {
      if (isFirst && phone.line.asked.last.startsWith('GET')) {
        server.keyVersion++;
      }
      isFirst = false;
    };
    expect(await phone.vault.changeKeys(code: code), isNull);
    phone.line.whileWaiting = null;

    final tablet = _Phone(tester, server, device: 2);
    await tablet.open();
    expect(await tablet.enter(_password), DiaryTrouble.wrongSecret);
    expect(
      (await tablet.vault.tryToOpen(code, way: DiarySecret.recovery)).trouble,
      isNull,
    );
    expect(await tablet.enter('brand-new-password'), isNull);

    phone.line.travel = () => Travel.losesRequest;
    expect(
      await phone.vault.changeKeys(password: 'never-arrives-there'),
      DiaryTrouble.unreachable,
    );
    await phone.close();
    await tablet.close();
  });

  testWidgets('turned on without an answer, the same is tried again', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    final start = phone.vault.prepare(_password);
    phone.line.travel = () => Travel.losesAnswer;
    expect(await phone.vault.turnOn(start), DiaryTrouble.unreachable);
    expect(phone.status, DiaryVaultStatus.off);
    expect(phone.safe.key, isNull);
    phone.line.travel = () => Travel.arrives;
    expect(await phone.vault.turnOn(start), isNull);
    await phone.wait(Duration.zero);
    expect(server.count, 1);
    await phone.close();
  });

  testWidgets('another password after no answer is the one that counts', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    final start = phone.vault.prepare(_password);
    phone.line.travel = () => Travel.losesAnswer;
    expect(await phone.vault.turnOn(start), DiaryTrouble.unreachable);
    phone.line.travel = () => Travel.arrives;
    // The code may be on paper already.
    final next = phone.vault.prepare('second-thoughts-here', before: start);
    expect(next.code, start.code);
    expect(await phone.vault.turnOn(next), isNull);
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.open);
    expect(server.count, 1);

    final tablet = _Phone(tester, server, device: 2);
    await tablet.open();
    expect(await tablet.enter(_password), DiaryTrouble.wrongSecret);
    final byCode = await tablet.vault.tryToOpen(
      start.code,
      way: DiarySecret.recovery,
    );
    expect(byCode.trouble, isNull);
    expect(await tablet.enter('second-thoughts-here'), isNull);
    await tablet.wait(Duration.zero);
    expect(tablet.textOf(_on(18)), '글');

    // Both have to open the same pages, whichever of them was sent first.
    final another = _Phone(tester, server, device: 3);
    await another.open();
    final again = await another.vault.tryToOpen(
      start.code,
      way: DiarySecret.recovery,
    );
    expect(await another.vault.enter(again.opening!), isNull);
    await another.wait(Duration.zero);
    expect(another.textOf(_on(18)), '글');
    await phone.close();
    await tablet.close();
    await another.close();
  });

  testWidgets('a phone out of memory says so, and tries again', (tester) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    phone.locker.isOut = true;
    final start = phone.vault.prepare(_password);
    await phone.wait(Duration.zero);
    expect(await phone.vault.turnOn(start), DiaryTrouble.refused);
    expect(server.vault, isNull);
    phone.locker.isOut = false;
    expect(await phone.vault.turnOn(start), isNull);
    await phone.wait(Duration.zero);

    phone.locker.isOut = true;
    expect(
      await phone.vault.changeKeys(password: 'brand-new-password'),
      DiaryTrouble.refused,
    );
    final tablet = _Phone(tester, server, device: 2)..locker.isOut = true;
    await tablet.open();
    expect(await tablet.enter(_password), DiaryTrouble.refused);
    tablet.locker.isOut = false;
    expect(await tablet.enter(_password), isNull);
    await phone.close();
    await tablet.close();
  });

  testWidgets('whoever signs in asks after the phone has looked for the key', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    await phone.turnOn();
    await phone.wait(Duration.zero);
    final tablet = _Phone(tester, server, device: 2, uid: null);
    await tablet.open();
    expect(tablet.status, DiaryVaultStatus.off);

    final slow = tablet.safe.holdsBack = Completer();
    tablet.signIn('A');
    final asking = tablet.vault.check();
    await tablet.wait(Duration.zero);
    slow.complete();
    expect(await asking, isNull);
    expect(tablet.status, DiaryVaultStatus.closed);
    await phone.close();
    await tablet.close();
  });

  testWidgets('another phone may have been first', (tester) async {
    final phone = _Phone(tester, server);
    final tablet = _Phone(tester, server, device: 2);
    await phone.open();
    await tablet.open();
    phone.write(_on(18), '글');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    expect(await tablet.turnOn('something-else-here'), DiaryTrouble.alreadyOn);
    expect(tablet.status, DiaryVaultStatus.closed);
    expect(tablet.vault.count.value, 1);
    expect(tablet.safe.key, isNull);
    expect(await tablet.enter(_password), isNull);
    await phone.close();
    await tablet.close();
  });

  testWidgets('turning it off leaves every phone what is on it', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    final tablet = _Phone(tester, server, device: 2);
    await phone.open();
    phone.write(_on(18), '폰에서');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    await tablet.open();
    await tablet.enter(_password);
    await tablet.wait(Duration.zero);
    phone.write(_on(19), '마지막 글');
    await phone.wait(const Duration(seconds: 2));
    tablet.news.clear();

    // Everything is brought here before it goes.
    phone.write(_on(20), '보내기 전');
    expect(await tablet.vault.turnOff(), isNull);
    expect(tablet.textOf(_on(19)), '마지막 글');
    expect(tablet.status, DiaryVaultStatus.off);
    expect(tablet.safe.key, isNull);
    expect(tablet.vault.placeOf(_on(19)), DiaryPlace.phone);
    // Whoever did it knows.
    expect(tablet.news, isEmpty);
    expect(server.vault, isNull);

    await phone.wait(const Duration(seconds: 2));
    expect(phone.status, DiaryVaultStatus.off);
    expect(phone.news.last, isA<DiaryTurnedOff>());
    expect(phone.textOf(_on(18)), '폰에서');
    expect(phone.textOf(_on(20)), '보내기 전');
    expect(phone.safe.key, isNull);

    // Begun anew, it is another diary with everything in it.
    expect(await phone.turnOn('second-time-around'), isNull);
    await phone.wait(Duration.zero);
    expect(server.count, 3);
    await tablet.vault.refresh();
    expect(tablet.status, DiaryVaultStatus.closed);
    expect(await tablet.enter('second-time-around'), isNull);
    await tablet.wait(Duration.zero);
    expect(tablet.textOf(_on(20)), '보내기 전');
    // What was the same on both is not there twice.
    expect(tablet.textOf(_on(18)), '폰에서');
    await phone.close();
    await tablet.close();
  });

  testWidgets('what only a later version can read is not thrown away', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(17), '글');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    final (:vaultId, :bytes) = phone.safe.key!;
    server.opened[2] = vaultId;
    server.answer(
      2,
      'POST',
      '/v1/diary/sync',
      body: {
        'vaultId': vaultId,
        'cursor': null,
        'changes': [
          {
            'id': DiaryCipher(vaultId: vaultId, key: bytes).idOf(_on(18)),
            'baseVersion': 0,
            'body': base64Encode([1, ...List.filled(40, 7)]),
            'photoHash': null,
          },
        ],
        'more': false,
      },
    );
    expect(await phone.vault.turnOff(), DiaryTrouble.outdated);
    expect(server.count, 2);
    expect(phone.status, DiaryVaultStatus.open);
    expect(phone.vault.refusalOf(_on(18)), contains('업데이트'));
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.refused);
    await phone.close();
  });

  testWidgets('a closed phone can turn it off as well', (tester) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    final tablet = _Phone(tester, server, device: 2);
    await tablet.open();
    expect(await tablet.vault.turnOff(), isNull);
    expect(server.vault, isNull);
    expect(tablet.status, DiaryVaultStatus.off);

    phone.line.travel = () => Travel.losesRequest;
    expect(await phone.vault.turnOff(), DiaryTrouble.unreachable);
    expect(phone.status, DiaryVaultStatus.open);
    phone.line.travel = () => Travel.arrives;
    await phone.close();
    await tablet.close();
  });

  testWidgets('locked from afar, it asks for the password and goes on', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    phone.news.clear();

    final tablet = _Phone(tester, server, device: 2);
    await tablet.open();
    await tablet.enter(_password);
    expect(await tablet.vault.lockDevice(1), isNull);

    await phone.vault.heardOfLock();
    expect(phone.status, DiaryVaultStatus.closed);
    expect(phone.safe.key, isNull);
    expect(phone.news.single, isA<DiaryLockedFromAfar>());
    phone.write(_on(18), '글\n그사이 쓴 줄');
    await phone.wait(const Duration(seconds: 3));
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.closed);

    // The page it has is not one that waits for the password.
    expect(phone.vault.count.value, 1);
    expect(phone.vault.unseen.value, 0);
    tablet
      ..write(_on(20), '다른 기기에서')
      ..write(_on(21), '쓴 두 장');
    await tablet.wait(const Duration(seconds: 2));
    await phone.vault.check();
    expect(phone.vault.unseen.value, 2);
    phone.write(_on(18), null);
    phone.write(_on(16), '여기에만 있는 글');
    expect(phone.vault.unseen.value, 2);
    phone.write(_on(16), null);
    phone.write(_on(18), '글\n그사이 쓴 줄');

    expect(await phone.enter(_password), isNull);
    await phone.wait(Duration.zero);
    await tablet.vault.refresh();
    expect(tablet.textOf(_on(18)), '글\n그사이 쓴 줄');
    final arrived = phone.news.last as DiaryArrived;
    expect(arrived.met.joined, isEmpty);
    expect(arrived.count, 2);
    expect(phone.vault.unseen.value, 0);

    // It counts as locked where nobody can say otherwise.
    phone.line.travel = () => Travel.losesRequest;
    await phone.vault.heardOfLock();
    expect(phone.status, DiaryVaultStatus.closed);

    // And without the push, the next exchange says so.
    await tablet.vault.lockDevice(2);
    tablet.write(_on(19), '더');
    await tablet.wait(const Duration(seconds: 2));
    expect(tablet.status, DiaryVaultStatus.closed);
    expect(tablet.news.last, isA<DiaryLockedFromAfar>());
    await phone.close();
    await tablet.close();
  });

  testWidgets('signing out closes it, and somebody else sees nothing', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    await phone.turnOn();
    await phone.wait(Duration.zero);

    phone.write(_on(19), '나가기 전에');
    await phone.vault.finish();
    expect(server.count, 2);
    expect(phone.safe.key, isNull);
    phone.signIn(null);
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.off);
    expect(phone.textOf(_on(19)), '나가기 전에');

    // Back again, it goes on where it was.
    phone.signIn('A');
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.closed);
    phone.line.requests.clear();
    expect(await phone.enter(_password), isNull);
    await phone.wait(Duration.zero);
    expect(phone.line.requests.first['cursor'], isNotNull);
    expect(phone.line.requests.first['changes'], isEmpty);

    // Another account has another diary, or none.
    phone.line.server = FakeDiaryServer(hashOf: DiaryPhotos.hashOf);
    phone.signIn('B');
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.off);
    expect(phone.safe.key, isNull);
    expect(phone.posts, isNotEmpty);
    phone.line.asked.clear();
    phone.write(_on(20), '다른 계정에서');
    await phone.wait(const Duration(seconds: 3));
    expect(phone.line.asked, isEmpty);
    await phone.close();
  });

  testWidgets('the sign-in that ended elsewhere takes the key along', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    await phone.turnOn();
    await phone.wait(Duration.zero);
    expect(phone.safe.key, isNotNull);
    phone.signIn(null);
    await phone.wait(Duration.zero);
    expect(phone.safe.key, isNull);
    await phone.close();
  });

  testWidgets('without a connection it waits, and says so', (tester) async {
    final phone = _Phone(tester, server);
    await phone.open();
    await phone.turnOn();
    await phone.wait(Duration.zero);
    phone.line
      ..travel = (() => Travel.losesRequest)
      ..asked.clear();
    // With nothing to send, nothing waits.
    expect(await phone.vault.sync(), DiaryTrouble.unreachable);
    expect(phone.vault.isWaiting, isFalse);
    phone.line.travel = () => Travel.arrives;
    await phone.vault.sync();
    phone.line
      ..travel = (() => Travel.losesRequest)
      ..asked.clear();
    phone.write(_on(18), '지하 탈의실에서');
    expect(phone.vault.isWaiting, isFalse);
    await phone.wait(const Duration(seconds: 1));
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.waiting);
    expect(phone.vault.isWaiting, isTrue);
    expect(phone.posts, hasLength(1));
    // More of it does not mean more attempts.
    phone.write(_on(18), '지하 탈의실에서 쓴다');
    await phone.wait(const Duration(seconds: 1));
    expect(phone.posts, hasLength(1));
    await phone.wait(const Duration(seconds: 3));
    expect(phone.posts, hasLength(2));
    for (var i = 0; i < 20; i++) {
      await phone.wait(const Duration(minutes: 1));
    }
    expect(phone.posts.length, inInclusiveRange(5, 12));

    // Offline from the start, it is known all the same.
    await phone.close();
    phone.isOffered = false;
    await phone.open();
    expect(phone.status, DiaryVaultStatus.open);
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.waiting);

    phone.line.travel = () => Travel.arrives;
    resume(tester);
    await phone.wait(Duration.zero);
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.account);
    expect(phone.vault.isWaiting, isFalse);
    expect(server.count, 1);
    await phone.close();
  });

  testWidgets('tells in the background only once somebody looks', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '폰에서');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    final tablet = _Phone(tester, server, device: 2);
    await tablet.open();
    await tablet.enter(_password);
    await tablet.wait(Duration.zero);
    tablet.write(_on(18), '폰에서\n태블릿에서');
    await tablet.wait(const Duration(seconds: 2));
    phone.news.clear();

    phone.line.travel = () => Travel.losesRequest;
    phone.write(_on(18), '폰에서\n폰에서 더');
    await phone.wait(const Duration(seconds: 1));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
    phone.line.travel = () => Travel.arrives;
    await phone.vault.refresh();
    expect(phone.textOf(_on(18)), '폰에서\n태블릿에서\n폰에서 더');
    expect(phone.news, isEmpty);
    resume(tester, leaves: false);
    expect((phone.news.single as DiaryPagesMet).met.joined, {_on(18)});
    await phone.wait(Duration.zero);
    await phone.close();
    await tablet.close();
  });

  testWidgets('an older server is asked for nothing', (tester) async {
    final phone = _Phone(tester, server)..isOffered = false;
    await phone.open();
    expect(phone.status, DiaryVaultStatus.notOffered);
    expect(phone.line.asked, isEmpty);

    // It knows phones by name, and nothing of diaries yet.
    phone.isOffered = true;
    server.isOld = true;
    await phone.vault.check();
    expect(phone.status, DiaryVaultStatus.off);
    expect(await phone.turnOn(), DiaryTrouble.notOffered);
    expect(phone.status, DiaryVaultStatus.notOffered);

    // It may have learned of them since.
    server.isOld = false;
    await phone.wait(const Duration(minutes: 9));
    expect(await phone.vault.check(), DiaryTrouble.notOffered);
    await phone.wait(const Duration(minutes: 1));
    expect(await phone.vault.check(), isNull);
    expect(phone.status, DiaryVaultStatus.off);
    expect(await phone.turnOn(), isNull);
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.open);
    await phone.close();
  });

  testWidgets('a guest hears of it, and has to sign in for it', (tester) async {
    final phone = _Phone(tester, server, uid: null);
    await phone.open();
    phone.write(_on(18), '글');
    expect(phone.status, DiaryVaultStatus.off);
    expect(phone.line.asked, isEmpty);
    expect(await phone.vault.check(), DiaryTrouble.signedOut);
    expect(await phone.turnOn(), DiaryTrouble.signedOut);
    phone.signIn('A');
    await phone.wait(Duration.zero);
    expect(await phone.turnOn(), isNull);
    await phone.wait(Duration.zero);
    expect(server.count, 1);
    await phone.close();
  });

  testWidgets('a safe that is shut or full takes nothing away', (tester) async {
    final phone = _Phone(tester, server);
    phone.safe.isFull = true;
    await phone.open();
    phone.write(_on(18), '글');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.open);
    expect(server.count, 1);

    // Closed and opened, the password is asked for.
    await phone.close();
    await phone.open();
    expect(phone.status, DiaryVaultStatus.closed);
    phone.safe.isFull = false;
    await phone.enter(_password);
    await phone.close();

    // Not unlocked yet since the phone was started.
    phone.safe.isShut = true;
    await phone.open();
    expect(phone.status, isNull);
    phone.write(_on(19), '더');
    phone.safe.isShut = false;
    resume(tester);
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.open);
    await phone.wait(const Duration(seconds: 2));
    expect(server.count, 2);
    await phone.close();
  });

  testWidgets('a key without its ledger is thrown away', (tester) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    await phone.close();

    // The app was deleted and is back. An iPhone still has the key.
    final again = _Phone(tester, server);
    again.safe.key = phone.safe.key;
    await again.open();
    expect(again.safe.key, isNull);
    expect(again.status, DiaryVaultStatus.closed);
    expect(again.vault.count.value, 1);
    await again.close();
  });

  testWidgets('what is written while it is turned off stays here', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    await phone.turnOn();
    await phone.wait(Duration.zero);
    phone.news.clear();

    // The answer takes its time, and somebody writes on.
    final holdsBack = Completer<void>();
    phone.line.whileWaiting = () {
      if (phone.line.asked.last.startsWith('DELETE')) return;
      phone.line
        ..whileWaiting = null
        ..holdsBack = holdsBack;
    };
    final turnedOff = phone.vault.turnOff();
    await tester.pump();
    expect(phone.line.asked.last, 'DELETE /v1/diary/vault');
    phone.write(_on(18), '그사이에');
    await phone.wait(const Duration(seconds: 2));
    expect(phone.line.asked.last, 'DELETE /v1/diary/vault');
    holdsBack.complete();
    expect(await turnedOff, isNull);
    await phone.wait(const Duration(seconds: 2));
    // Nobody else turned it off.
    expect(phone.news, isEmpty);
    expect(phone.textOf(_on(18)), '그사이에');
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.phone);
    await phone.close();
  });

  testWidgets('an answer from before it was turned on closes nothing', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    final holdsBack = phone.line.holdsBack = Completer<void>();
    // It is told that there is none, and hears of it too late.
    final checked = phone.vault.check();
    await tester.pump();
    phone.line.holdsBack = null;
    expect(await phone.turnOn(), isNull);
    holdsBack.complete();
    await checked;
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.open);
    expect(phone.safe.key, isNotNull);
    await phone.close();
  });

  testWidgets('what comes up during an exchange is looked for after it', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    await phone.turnOn();
    await phone.wait(Duration.zero);
    final tablet = _Phone(tester, server, device: 2);
    await tablet.open();
    await tablet.enter(_password);
    await tablet.wait(Duration.zero);

    final holdsBack = tablet.line.holdsBack = Completer<void>();
    final first = tablet.vault.refresh();
    await tester.pump();
    tablet.line.holdsBack = null;
    phone.write(_on(18), '그사이 폰에서');
    await phone.wait(const Duration(seconds: 2));
    // The push about that arrives while the answer is still on its way.
    final second = tablet.vault.refresh();
    holdsBack.complete();
    await first;
    await second;
    await tablet.wait(Duration.zero);
    expect(tablet.textOf(_on(18)), '그사이 폰에서');
    await phone.close();
    await tablet.close();
  });

  testWidgets('what one account has says nothing about another', (
    tester,
  ) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    phone.signIn(null);
    await phone.wait(Duration.zero);
    // Signed out, the page is still in the account.
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.closed);

    phone.line.travel = () => Travel.losesRequest;
    phone.signIn('B');
    await phone.wait(Duration.zero);
    expect(phone.status, DiaryVaultStatus.off);
    expect(phone.vault.placeOf(_on(18)), DiaryPlace.phone);
    expect(phone.vault.count.value, 0);
    await phone.close();
  });

  group('pages written with another account', () {
    /// A phone on which A wrote about two days, where B is signed in now.
    Future<_Phone> handedOver(
      WidgetTester tester, {
      bool wasOn = false,
      FakeDiaryServer? to,
    }) async {
      final phone = _Phone(tester, server);
      await phone.open();
      phone
        ..write(_on(17), '하루')
        ..write(_on(18), '이틀');
      if (wasOn) {
        await phone.turnOn();
        await phone.wait(Duration.zero);
      }
      phone.line.server = to ?? FakeDiaryServer(hashOf: DiaryPhotos.hashOf);
      phone.signIn('B');
      await phone.wait(Duration.zero);
      phone.news.clear();
      return phone;
    }

    for (final wasOn in [false, true]) {
      testWidgets('stay here unless somebody says so, '
          '${wasOn ? 'also those A has' : 'which A never had'}', (
        tester,
      ) async {
        final phone = await handedOver(tester, wasOn: wasOn);
        expect(phone.status, DiaryVaultStatus.off);
        expect(phone.vault.apart.value, 2);
        expect(phone.vault.asksAboutApart, isTrue);
        phone.write(_on(19), '사흘');
        expect(phone.vault.goesAlong(_on(18)), isFalse);
        expect(phone.vault.goesAlong(_on(19)), isTrue);
        expect(await phone.turnOn(), isNull);
        await phone.wait(Duration.zero);

        expect(phone.line.server.count, 1);
        expect((phone.news.single as DiaryArrived).count, 1);
        expect(phone.vault.count.value, 1);
        expect(phone.vault.asksAboutApart, isFalse);
        expect(phone.vault.placeOf(_on(18)), DiaryPlace.apart);
        expect(phone.vault.placeOf(_on(19)), DiaryPlace.account);

        // Neither do they once somebody writes on, or the app starts anew.
        phone.write(_on(18), '이틀, 그리고 더');
        await phone.wait(const Duration(seconds: 5));
        await phone.close();
        await phone.open();
        expect(phone.status, DiaryVaultStatus.open);
        phone.write(_on(17), '하루, 그리고 더');
        await phone.wait(const Duration(seconds: 5));
        expect(phone.line.server.count, 1);
        expect(phone.vault.apart.value, 2);
        expect(phone.vault.isWaiting, isFalse);
        expect(phone.textOf(_on(18)), '이틀, 그리고 더');
        await phone.close();
      });
    }

    testWidgets('go along with a yes, for this one time', (tester) async {
      final phone = await handedOver(tester);
      phone.vault.takesAlong = true;
      expect(phone.vault.goesAlong(_on(18)), isTrue);
      await phone.turnOn();
      expect(phone.vault.takesAlong, isFalse);
      await phone.wait(Duration.zero);
      expect(phone.line.server.count, 2);
      expect(phone.vault.apart.value, 0);
      expect(phone.vault.placeOf(_on(18)), DiaryPlace.account);

      // They are B's now, and somebody else is asked anew.
      phone.line.server = FakeDiaryServer(hashOf: DiaryPhotos.hashOf);
      phone.signIn('C');
      await phone.wait(Duration.zero);
      expect(phone.vault.takesAlong, isFalse);
      await phone.turnOn();
      await phone.wait(Duration.zero);
      expect(phone.line.server.count, 0);
      await phone.close();
    });

    testWidgets('a yes said to one account counts for no other', (
      tester,
    ) async {
      final phone = await handedOver(tester);
      phone.vault.takesAlong = true;
      phone.signIn('C');
      await phone.wait(Duration.zero);
      await phone.turnOn();
      await phone.wait(Duration.zero);
      expect(phone.line.server.count, 0);
      await phone.close();
    });

    testWidgets('can still go along later', (tester) async {
      final phone = await handedOver(tester);
      await phone.turnOn();
      await phone.wait(Duration.zero);
      expect(phone.line.server.count, 0);
      await phone.vault.takeAlong();
      expect(phone.line.server.count, 2);
      expect(phone.vault.apart.value, 0);
      expect(phone.vault.placeOf(_on(17)), DiaryPlace.account);
      await phone.close();
    });

    testWidgets('leave alone what the account has of that day', (tester) async {
      final (theirs, pad) = await turnedOn([17, 20]);
      final before = theirs.bodies;
      final phone = await handedOver(tester, to: theirs);
      expect(phone.status, DiaryVaultStatus.closed);
      expect(phone.vault.placeOf(_on(17)), DiaryPlace.apart);
      expect(await phone.enter(vaultPassword), isNull);
      await phone.wait(Duration.zero);
      expect(phone.textOf(_on(17)), '하루');
      expect(phone.textOf(_on(20)), '아이패드에서 쓴 20일');
      expect(theirs.bodies, before);

      // Taken out there it is still here.
      pad.write(_on(17), null);
      await pad.sync();
      await phone.vault.sync();
      expect(phone.textOf(_on(17)), '하루');
      pad.write(_on(17), '아이패드에서 다시');
      await pad.sync();
      await phone.vault.sync();
      expect(phone.textOf(_on(17)), '하루');

      // Taken out here, there is room for that of the account.
      phone.write(_on(17), null);
      await phone.wait(const Duration(seconds: 2));
      expect(phone.textOf(_on(17)), '아이패드에서 다시');
      expect(phone.vault.placeOf(_on(17)), DiaryPlace.account);
      expect(phone.vault.apart.value, 1);
      await pad.sync();
      expect(pad.textOf(_on(17)), '아이패드에서 다시');
      expect(theirs.count, 2);
      await phone.close();
    });

    testWidgets('are put together with those of the account on a yes', (
      tester,
    ) async {
      final (theirs, _) = await turnedOn([17]);
      final phone = await handedOver(tester, to: theirs);
      await phone.enter(vaultPassword);
      await phone.wait(Duration.zero);
      expect(phone.textOf(_on(17)), '하루');
      await phone.vault.takeAlong();
      expect(phone.textOf(_on(17)), '아이패드에서 쓴 17일\n하루');
      expect(theirs.count, 2);
      expect((phone.news.last as DiaryPagesMet).met.joined, {_on(17)});
      await phone.close();
    });

    testWidgets('that the account has word for word are its own', (
      tester,
    ) async {
      final phone = await handedOver(tester, wasOn: true);
      phone.vault.takesAlong = true;
      await phone.turnOn();
      await phone.wait(Duration.zero);
      phone.write(_on(18), '이틀, 그리고 더');
      await phone.wait(const Duration(seconds: 2));

      // Back with A, who has the first of them just like that.
      phone.line.server = server;
      phone.signIn('A');
      await phone.wait(Duration.zero);
      expect(phone.vault.apart.value, 2);
      await phone.enter(_password);
      await phone.wait(Duration.zero);
      expect(phone.vault.placeOf(_on(17)), DiaryPlace.account);
      expect(phone.vault.placeOf(_on(18)), DiaryPlace.apart);
      expect(phone.vault.apart.value, 1);
      await phone.close();
    });

    testWidgets('and gone on with here belong to neither alone', (
      tester,
    ) async {
      final phone = await handedOver(tester);
      phone.write(_on(18), '이틀, 그리고 더');
      phone.line.server = server;
      phone.signIn('A');
      await phone.wait(Duration.zero);
      expect(phone.vault.apart.value, 1);
      await phone.turnOn();
      await phone.wait(Duration.zero);
      expect(server.count, 1);
      expect(phone.vault.placeOf(_on(17)), DiaryPlace.account);
      expect(phone.vault.placeOf(_on(18)), DiaryPlace.apart);
      await phone.close();
    });

    testWidgets('stay here when the server counts anew', (tester) async {
      final phone = await handedOver(tester);
      phone.write(_on(19), '사흘');
      await phone.turnOn();
      await phone.wait(Duration.zero);
      phone.line.server.epoch++;
      await phone.vault.sync();
      expect(phone.line.server.count, 1);
      expect(phone.vault.placeOf(_on(18)), DiaryPlace.apart);
      expect(phone.vault.placeOf(_on(19)), DiaryPlace.account);
      await phone.close();
    });

    testWidgets('are known for that before any server kept a diary', (
      tester,
    ) async {
      final phone = _Phone(tester, server)..isOffered = false;
      await phone.open();
      phone.write(_on(17), '하루');
      await phone.close();
      phone.line.uid = 'B';
      await phone.open();
      phone
        ..write(_on(18), '이틀')
        ..isOffered = true;
      await phone.vault.refresh();
      expect(phone.vault.apart.value, 1);
      await phone.turnOn();
      await phone.wait(Duration.zero);
      expect(server.count, 1);
      expect(phone.vault.placeOf(_on(18)), DiaryPlace.account);
      await phone.close();
    });

    testWidgets('are not those of a guest, who is whoever signs in first', (
      tester,
    ) async {
      final phone = _Phone(tester, server, uid: null);
      await phone.open();
      phone.write(_on(17), '하루');
      expect(phone.vault.apart.value, 0);
      phone.signIn('A');
      await phone.wait(Duration.zero);
      expect(phone.vault.apart.value, 0);
      phone.signIn('B');
      await phone.wait(Duration.zero);
      expect(phone.vault.apart.value, 1);
      await phone.close();
    });

    testWidgets('are noted as soon as the app starts with somebody signed in', (
      tester,
    ) async {
      final phone = _Phone(tester, server, uid: null);
      await phone.open();
      phone.write(_on(17), '하루');
      await phone.close();
      phone.line.uid = 'A';
      await phone.open();
      await phone.close();
      phone.line.uid = 'B';
      await phone.open();
      expect(phone.vault.apart.value, 1);
      await phone.close();
    });

    testWidgets('are those of an account that is gone', (tester) async {
      final phone = _Phone(tester, server);
      await phone.open();
      phone.write(_on(18), '글');
      await phone.turnOn();
      await phone.wait(Duration.zero);
      phone.vault.forgetAccount();
      phone
        ..signIn(null)
        ..line.server = FakeDiaryServer(hashOf: DiaryPhotos.hashOf)
        ..signIn('B');
      await phone.wait(Duration.zero);
      expect(phone.vault.asksAboutApart, isTrue);
      await phone.turnOn();
      await phone.wait(Duration.zero);
      expect(phone.line.server.count, 0);
      await phone.close();
    });

    testWidgets('are asked about once, not whenever the diary was locked', (
      tester,
    ) async {
      final phone = await handedOver(tester);
      await phone.turnOn();
      await phone.wait(Duration.zero);
      phone.line.server.opened.clear();
      await phone.vault.sync();
      await phone.close();
      await phone.open();
      expect(phone.status, DiaryVaultStatus.closed);
      expect(phone.vault.apart.value, 2);
      expect(phone.vault.asksAboutApart, isFalse);
      await phone.enter(_password);
      await phone.wait(Duration.zero);
      expect(phone.line.server.count, 0);
      await phone.close();
    });
  });

  testWidgets('leaving the service forgets the diary there', (tester) async {
    final phone = _Phone(tester, server);
    await phone.open();
    phone.write(_on(18), '글');
    await phone.turnOn();
    await phone.wait(Duration.zero);
    phone.vault.forgetAccount();
    expect(phone.status, DiaryVaultStatus.off);
    expect(phone.safe.key, isNull);
    expect(phone.textOf(_on(18)), '글');
    await phone.close();
  });
}
