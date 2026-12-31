import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_photos.dart';
import 'package:duty_it/app/services/diary/phone_lock.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_phone_lock.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final storage = MemoryStorage();
  late DateTime now;
  late DiaryBook book;
  late FakePhoneLock phone;
  late DiaryLock lock;

  final evening = (role: DiaryRole.nurse, day: dutyDate('2026-12-17'));

  /// The app as it starts, with what is on this phone.
  Future<void> start() async {
    final box = LocalBox.open(storage);
    final store = DutyStore(box: LocalBox.open(MemoryStorage()))..onInit();
    book = DiaryBook(
      store: store,
      box: box,
      photos: DiaryPhotos(files: MemoryPictures()),
      now: () => now,
    )..onInit();
    lock = DiaryLock(book: book, box: box, phone: phone, now: () => now)
      ..onInit();
    addTearDown(lock.onClose);
    await pumpEventQueue();
  }

  void go(AppLifecycleState state) => lock.didChangeAppLifecycleState(state);

  /// Leaves the app for a while.
  Future<void> leaveFor(Duration time) async {
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.hidden);
    go(AppLifecycleState.paused);
    now = now.add(time);
    go(AppLifecycleState.hidden);
    go(AppLifecycleState.inactive);
    go(AppLifecycleState.resumed);
    await pumpEventQueue();
  }

  setUp(() {
    storage.saved.clear();
    now = DateTime.utc(2026, 12, 18, 12);
    phone = FakePhoneLock();
  });

  test('asks for nobody while nothing is written', () async {
    await start();
    expect(lock.isLocked, isFalse);
    expect(await lock.open(), isTrue);
    expect(phone.asked, 0);
    // The first page stays open under the hands of whoever writes it.
    book.edit(evening, {'text': '첫 줄'});
    expect(lock.isLocked, isFalse);
  });

  test('opens for the owner alone', () async {
    await start();
    book.edit(evening, {'text': '첫 줄'});
    await pumpEventQueue();
    await start();
    expect(lock.isLocked, isTrue);

    phone.isOwner = false;
    expect(await lock.open(), isFalse);
    expect(lock.isLocked, isTrue);
    phone.isOwner = true;
    expect(await lock.open(), isTrue);
    expect(lock.isLocked, isFalse);
    expect(phone.asked, 2);
    // Once is enough.
    expect(await lock.open(), isTrue);
    expect(phone.asked, 2);
  });

  test('asks once, however many places want it open', () async {
    await start();
    book.edit(evening, {'text': '첫 줄'});
    expect(await Future.wait([lock.open(), lock.open()]), [true, true]);
    expect(phone.asked, 1);
  });

  test('locks again after a minute away', () async {
    await start();
    book.edit(evening, {'text': '첫 줄'});
    await lock.open();
    await leaveFor(const Duration(seconds: 50));
    expect(lock.isLocked, isFalse);
    await leaveFor(const Duration(seconds: 61));
    expect(lock.isLocked, isTrue);

    await lock.open();
    // A clock that was set back is no way in.
    await leaveFor(const Duration(days: -1));
    expect(lock.isLocked, isTrue);
  });

  test('a phone without a lock has no owner to ask for', () async {
    phone
      ..has = null
      ..isOwner = false;
    await start();
    expect(await lock.askForOwner(), isTrue);
    expect(phone.asked, 0);
  });

  test('lies open on a phone without a lock, until it has one', () async {
    phone.has = null;
    await start();
    book.edit(evening, {'text': '첫 줄'});
    expect(lock.isLocked, isFalse);
    phone.has = UnlockWay.passcode;
    await leaveFor(const Duration(minutes: 5));
    expect(lock.isLocked, isTrue);
    expect(lock.way.value, UnlockWay.passcode);
  });

  test('is turned off by the owner alone', () async {
    await start();
    book.edit(evening, {'text': '첫 줄'});
    await lock.open();
    phone.isOwner = false;
    expect(await lock.turn(on: false), isFalse);
    expect(lock.isOn.value, isTrue);
    phone.isOwner = true;
    expect(await lock.turn(on: false), isTrue);
    await pumpEventQueue();

    await start();
    expect(lock.isOn.value, isFalse);
    expect(lock.isLocked, isFalse);
    // Turned on again it stays open for now.
    expect(await lock.turn(on: true), isTrue);
    expect(lock.isLocked, isFalse);
    await leaveFor(const Duration(minutes: 5));
    expect(lock.isLocked, isTrue);
  });

  test('hides what is open while the app is being left', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await start();
    book.edit(evening, {'text': '첫 줄'});
    await lock.open();
    go(AppLifecycleState.inactive);
    expect(lock.isOutOfSight.value, isTrue);
    go(AppLifecycleState.resumed);
    expect(lock.isOutOfSight.value, isFalse);

    await lock.turn(on: false);
    go(AppLifecycleState.inactive);
    expect(lock.isOutOfSight.value, isFalse);
  });

  test('tells Android while there is something to hide', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await start();
    expect(phone.staysOut, isNull);
    book.edit(evening, {'text': '첫 줄'});
    expect(await lock.open(), isTrue);
    expect(phone.staysOut, isTrue);
    await leaveFor(const Duration(minutes: 5));
    expect(phone.staysOut, isFalse);
  });

  test('knows how a phone unlocks', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('com.dutyit.app/lock');
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(await const PhoneLock().way(), isNull);
    for (final (told, way) in const [
      ('face', UnlockWay.face),
      ('faceOff', UnlockWay.faceOff),
      ('finger', UnlockWay.finger),
      ('biometric', UnlockWay.biometric),
      ('screen', UnlockWay.screen),
      ('something new', null),
      (null, null),
    ]) {
      messenger.setMockMethodCallHandler(channel, (_) async => told);
      expect(await const PhoneLock().way(), way);
    }
  });
}
