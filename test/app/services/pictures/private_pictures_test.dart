import 'dart:typed_data';

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:duty_it/app/services/pictures/private_pictures.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/own_pictures.dart';

final _green = ownPicture(0x5A8C64);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryPictures files;
  late FakePictureLine line;
  late PrivatePictures pictures;
  late DateTime now;

  /// The app as it is after it was closed and opened again.
  void open() {
    pictures = PrivatePictures(files: files, line: line, now: () => now)
      ..onStart();
  }

  setUp(() {
    files = MemoryPictures();
    line = FakePictureLine();
    now = DateTime(2026, 12, 8, 12);
    open();
  });

  tearDown(() => pictures.onDelete());

  /// Waits until [hash] is here, or it is clear that it will not come.
  Future<OwnPicture?> come(String hash) async {
    pictures.find(hash);
    for (var i = 0; i < 40 && pictures.find(hash) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return pictures.find(hash);
  }

  test('has what was kept back after the app was closed', () async {
    final hash = await pictures.keep(_green);
    expect(hash, hashOf(_green));
    expect(pictures.find(hash)?.shape.width, closeTo(1.52, .001));
    expect(pictures.find(hash)?.shape.height, 1.9);

    open();
    expect(pictures.find(hash), isNull);
    expect(pictures.revision.value, 0);
    expect((await come(hash))?.day.width, 24);
    expect(pictures.revision.value, 1);
    // Nobody had to be asked for it.
    expect(line.asked, isEmpty);
  });

  test(
    'brings many of them a few at a time, and tells of them together',
    () async {
      final all = [for (var i = 0; i < 100; i++) ownPicture(i * 0x020301)];
      for (final file in all) {
        line.stored[('A', hashOf(file))] = file;
      }
      for (final file in all) {
        pictures.find(hashOf(file));
      }
      await Future<void>.delayed(Duration.zero);
      expect(line.asked.length, lessThanOrEqualTo(4));

      for (final file in all) {
        expect(await come(hashOf(file)), isNotNull);
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(line.asked.length, 100);
      expect(pictures.revision.value, inInclusiveRange(1, 40));
    },
  );

  test('has it darker by night, and warmer towards the ground', () async {
    final hash = await pictures.keep(ownPicture(0xFFFFFF));
    final data = await pictures.find(hash)!.night.toByteData();
    final bytes = data!.buffer.asUint8List();
    ({int r, int b}) at(int x, int y) =>
        (r: bytes[(y * 24 + x) * 4], b: bytes[(y * 24 + x) * 4 + 2]);
    expect(at(0, 0).b, greaterThan(at(0, 0).r));
    expect(at(23, 29).r, greaterThan(at(23, 29).b));
    expect(at(0, 0).r, lessThan(200));
  });

  test('gets one that was made on another phone from the account', () async {
    final hash = hashOf(_green);
    line.stored[('A', hash)] = _green;
    expect((await come(hash))?.day.width, 24);
    expect(files.files.keys, [hash]);
    expect(line.asked, [hash]);
  });

  test('takes nothing but the picture that was named', () async {
    final hash = hashOf(_green);
    line.stored[('A', hash)] = ownPicture(0xCC0000);
    expect(await come(hash), isNull);
    expect(files.files, isEmpty);
  });

  test(
    'asks once for one the account has not, until another signs in',
    () async {
      final hash = hashOf(_green);
      line.stored[('B', hash)] = _green;
      expect(await come(hash), isNull);
      expect(line.asked, hasLength(1));
      line.account = 'B';
      expect(await come(hash), isNotNull);
      expect(line.asked, hasLength(2));
    },
  );

  test('asks nobody without an account', () async {
    line.account = null;
    expect(await come(hashOf(_green)), isNull);
    expect(line.asked, isEmpty);
  });

  test('shows none that is broken', () async {
    files.files['broken'] = Uint8List.fromList([1, 2, 3]);
    expect(await come('broken'), isNull);
  });

  test('shows one it has no room to keep', () async {
    final hash = hashOf(_green);
    line.stored[('A', hash)] = _green;
    files.isFull = true;
    expect(await come(hash), isNotNull);
    // Made here, it would be gone with the app.
    await expectLater(pictures.keep(ownPicture(0xCC0000)), throwsStateError);
  });

  testWidgets('asks again once the server may answer', (tester) async {
    final hash = hashOf(_green);
    line
      ..stored[('A', hash)] = _green
      ..trouble = DutySyncFailure.unreachable;
    pictures.find(hash);
    await tester.pump();
    pictures.find(hash);
    await tester.pump(const Duration(seconds: 4));
    expect(line.asked, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    expect(line.asked, hasLength(2));
    // Then it leaves more time.
    await tester.pump(const Duration(seconds: 19));
    expect(line.asked, hasLength(2));
    line.trouble = null;
    await tester.pump(const Duration(seconds: 1));
    expect(line.asked, hasLength(3));
    for (var i = 0; i < 20 && pictures.revision.value == 0; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    expect(pictures.find(hash), isNotNull);
  });

  group('for the account', () {
    test('sends one that was made here once in a while', () async {
      final hash = await pictures.keep(_green);
      expect(await pictures.send(hash), isNull);
      expect(line.stored[('A', hash)], _green);
      now = now.add(const Duration(minutes: 9));
      expect(await pictures.send(hash), isNull);
      expect(line.sent, hasLength(1));
      // The server forgets those nobody uses for a week.
      now = now.add(const Duration(minutes: 1));
      expect(await pictures.send(hash), isNull);
      expect(line.sent, hasLength(2));
      line.account = 'B';
      expect(await pictures.send(hash), isNull);
      expect(line.stored.keys, [('A', hash), ('B', hash)]);
    });

    test('says what became of it, and tries again', () async {
      final hash = await pictures.keep(_green);
      line.trouble = DutySyncFailure.refused;
      expect(await pictures.send(hash), DutySyncFailure.refused);
      line.trouble = null;
      expect(await pictures.send(hash), isNull);
      expect(line.sent, hasLength(2));
    });

    test('leaves out one that came from another phone', () async {
      expect(await pictures.send(hashOf(_green)), isNull);
      expect(line.sent, isEmpty);
    });
  });
}
