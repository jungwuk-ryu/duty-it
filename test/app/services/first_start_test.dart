import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/first_start.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/duty_space.dart';
import '../../helpers/memory_box.dart';

const _roster = DutyRecords.boxName;

void main() {
  /// What the phone keeps, by the names of the boxes.
  late Map<String, MemoryStorage> phone;

  /// As the app has them open, from one start to the next.
  late Map<String, LocalBox> boxes;

  setUp(() => phone = {});
  tearDown(closeDutySpace);

  LocalBox boxOf(String name) => boxes.putIfAbsent(
    name,
    () => LocalBox.open(phone.putIfAbsent(name, MemoryStorage.new)),
  );

  /// A start of the app, up to where it decides whether to ask.
  Future<FirstStart> start({bool isSignedIn = false}) async {
    closeDutySpace();
    boxes = {};
    final first = Get.put(
      FirstStart(isSignedIn: () => isSignedIn, boxOf: boxOf),
    );
    await first.look(['lists', 'account']);
    return first;
  }

  Future<void> saved() => pumpEventQueue();

  test('asks on a phone new to the app, until somebody has said', () async {
    var first = await start();
    expect(first.isAsking.value, isTrue);

    // The lists were saved in the meantime, and the app closed.
    await saved();
    phone['lists']!.saved['page'] = '…';
    first = await start();
    expect(first.isAsking.value, isTrue);

    first.settle();
    await saved();
    first = await start();
    expect(first.isAsking.value, isFalse);
  });

  test('never asks whoever had the app before', () async {
    for (final (what, leave) in [
      ('a roster', () => phone[_roster]!.saved['days'] = {'2026-12-08': 'D'}),
      ('lists', () => phone['lists']!.saved['page'] = '…'),
      ('settings of an account', () => phone['account']!.saved['id'] = 1),
      (
        'nothing but the note of an earlier version',
        () =>
            phone
                    .putIfAbsent(FirstStart.earlierBoxName, MemoryStorage.new)
                    .saved['old_version'] =
                '1.6.0',
      ),
    ]) {
      phone.clear();
      await start();
      for (final storage in phone.values) {
        storage.saved.clear();
      }
      leave();
      var first = await start();
      expect(first.isAsking.value, isFalse, reason: what);

      // Not even once that has gone.
      await saved();
      for (final MapEntry(key: name, value: storage) in phone.entries) {
        if (name != _roster) storage.saved.clear();
      }
      first = await start();
      expect(first.isAsking.value, isFalse, reason: what);
    }
  });

  test('never asks whoever the phone still knows the account of', () async {
    final first = await start(isSignedIn: true);
    expect(first.isAsking.value, isFalse);
    await saved();
    expect((await start()).isAsking.value, isFalse);
  });

  test(
    'says nothing where something cannot be read, and looks again',
    () async {
      for (final name in [_roster, 'lists', FirstStart.earlierBoxName]) {
        phone.clear();
        phone[name] = MemoryStorage()..isReadable = false;
        expect((await start()).isAsking.value, isFalse, reason: name);
        await saved();
        phone[name]!.isReadable = true;
        expect((await start()).isAsking.value, isTrue, reason: name);
      }
    },
  );

  group('a role', () {
    Future<(FirstStart, DutyStore)> startWithStore() async {
      final first = await start();
      final store = Get.put(DutyStore(box: boxOf(_roster)));
      first.follow(store);
      return (first, store);
    }

    test('is the answer, wherever it was chosen', () async {
      final (first, store) = await startWithStore();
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
      final (first, store) = await startWithStore();
      store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      first.isAsking.value = true;
      first.follow(store);
      expect(first.isAsking.value, isFalse);
    });
  });
}
