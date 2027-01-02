import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/first_start.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/duty_space.dart';
import '../../helpers/memory_box.dart';

void main() {
  /// What the phone keeps of the roster, and who it is for.
  late MemoryStorage phone;
  late LocalBox box;

  setUp(() => phone = MemoryStorage());
  tearDown(closeDutySpace);

  /// A start of the app, up to where it decides whether to ask.
  Future<FirstStart> start() async {
    closeDutySpace();
    box = LocalBox.open(phone);
    final first = Get.put(FirstStart(boxOf: (_) => box));
    await first.look();
    return first;
  }

  Future<DutyStore> follow(FirstStart first) async {
    final store = Get.put(DutyStore(box: box));
    first.follow(store);
    return store;
  }

  Future<void> saved() => pumpEventQueue();

  test('asks until somebody has said', () async {
    var first = await start();
    expect(first.isAsking.value, isTrue);

    // The app was closed over the question.
    first = await start();
    expect(first.isAsking.value, isTrue);

    first.settle();
    await saved();
    first = await start();
    expect(first.isAsking.value, isFalse);
  });

  test('asks whoever had the app before it asked', () async {
    // As the betas kept it for everybody who came from an earlier version.
    phone.saved = {
      'local/firstStart': 'settled',
      'local/hidesInvitation': true,
    };
    expect((await start()).isAsking.value, isTrue);
  });

  test('asks nobody who has said where they stand', () async {
    for (final role in DutyRole.values) {
      phone = MemoryStorage();
      final store = await follow(await start());
      store.saveSettings(DutySpaceSettings(role: role));
      await saved();
      // Before there was the question, nothing but the role was kept.
      phone.saved.remove('local/saidWhatFirst');
      expect((await start()).isAsking.value, isFalse, reason: role.code);
    }
  });

  test(
    'says nothing where the answer cannot be read, and looks again',
    () async {
      phone.isReadable = false;
      expect((await start()).isAsking.value, isFalse);
      await saved();
      phone.isReadable = true;
      expect((await start()).isAsking.value, isTrue);
    },
  );

  group('a role', () {
    test('is the answer, wherever it was chosen', () async {
      final first = await start();
      final store = await follow(first);
      expect(first.isAsking.value, isTrue);
      store.saveSettings(const DutySpaceSettings(opensFirst: false));
      await saved();
      expect(first.isAsking.value, isTrue);
      store.saveSettings(const DutySpaceSettings(role: DutyRole.waiting));
      await saved();
      expect(first.isAsking.value, isFalse);
      expect((await start()).isAsking.value, isFalse);
    });

    test('that is already there needs no question', () async {
      final first = await start();
      final store = await follow(first);
      store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      first.isAsking.value = true;
      first.follow(store);
      expect(first.isAsking.value, isFalse);
    });
  });
}
