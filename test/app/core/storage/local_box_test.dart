import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:duty_it/app/core/storage/box_io.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;
  const name = 'appSettings';
  File file(String suffix, [String box = name]) =>
      File('${folder.path}/$box.$suffix');
  LocalBox open([String box = name]) =>
      LocalBox.open(BoxStorage(box, directory: () async => folder));

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('duit-local-');
  });
  tearDown(() => folder.delete(recursive: true));

  test('a new installation needs no disk space to open a box', () async {
    final box = open();
    expect(await box.initStorage, isTrue);
    expect(box.keys, isEmpty);
    expect(await folder.list().toList(), isEmpty);
  });

  for (final files in [
    ['gs'],
    ['bak'],
    ['gs', 'bak'],
  ]) {
    test('empty GetStorage placeholders $files allow the first save', () async {
      for (final suffix in files) {
        await file(suffix).create();
      }
      final box = open();
      expect(await box.initStorage, isTrue);
      expect(box.keys, isEmpty);
      await box.write('event_sorting_type', 'popular');
      final relaunched = open();
      expect(await relaunched.initStorage, isTrue);
      expect(relaunched.read('event_sorting_type'), 'popular');
    });
  }

  test('an empty backup cannot authorize replacing a truncated file', () async {
    await file('gs').writeAsString('{"choice":');
    await file('bak').create();
    final box = open();
    expect(await box.initStorage, isFalse);
    await expectLater(box.write('setting', true), throwsStateError);
    expect(await file('gs').readAsString(), '{"choice":');
  });

  for (final corrupt in <List<int>?>[
    null,
    [],
    [0xff],
    utf8.encode('{"theme":'),
  ]) {
    test('recovers legacy backup with primary $corrupt', () async {
      if (corrupt != null) await file('gs').writeAsBytes(corrupt);
      const backup = '{"theme":"dark","other":{"version":2}}';
      await file('bak').writeAsString(backup);
      final box = open();
      expect(await box.initStorage, isTrue);
      expect(box.read<String>('theme'), 'dark');
      expect(box.read<bool>('theme'), isNull);
      expect(await file('bak').readAsString(), backup);
      await box.write('consent', true);
      final expected = {...jsonDecode(backup) as Map, 'consent': true};
      for (final suffix in ['gs', 'bak']) {
        expect(jsonDecode(await file(suffix).readAsString()), expected);
      }
    });
  }

  test('unreadable data cannot be replaced by defaults', () async {
    await file('gs').writeAsString('["unknown shape"]');
    await file('bak').writeAsString('{"old":true}');
    final box = open();
    expect(await box.initStorage, isFalse);
    var warnings = 0;
    box.onSaveFailure = () => warnings++;
    await expectLater(box.write('local', true), throwsStateError);
    expect(warnings, 1);
    await box.retryFailedSave();
    expect(box.read('local'), isTrue);
    expect(await file('gs').readAsString(), '["unknown shape"]');
    expect(await file('bak').readAsString(), '{"old":true}');
  });

  test('a late plugin answer cannot overwrite the current session', () async {
    final directory = Completer<Directory>();
    await file('gs').writeAsString('{"theme":"dark"}');
    final box = LocalBox.open(
      BoxStorage(name, directory: () => directory.future),
      timeout: Duration.zero,
    );
    expect(await box.initStorage, isFalse);
    await expectLater(box.write('theme', 'light'), throwsStateError);
    directory.complete(folder);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(box.read('theme'), 'light');
    expect(await file('gs').readAsString(), '{"theme":"dark"}');
  });

  test(
    'a failed staging write preserves both copies and can be retried',
    () async {
      final box = open();
      await box.write('original', true);
      // Inject a real I/O failure before the rename without filling the disk.
      final blocked = await Directory(file('tmp').path).create();
      await expectLater(
        box.write('saved', true),
        throwsA(isA<FileSystemException>()),
      );
      for (final suffix in ['gs', 'bak']) {
        expect(jsonDecode(await file(suffix).readAsString()), {
          'original': true,
        });
      }
      await blocked.delete();
      await box.remove('original');
      final restored = open();
      expect(await restored.initStorage, isTrue);
      expect(restored.read('saved'), true);
      expect(restored.hasData('original'), false);
      expect(await file('tmp').exists(), isFalse);
      expect(await file('lock').length(), 0);
    },
  );

  test('a resume retries changes and warns only once per outage', () async {
    final box = open();
    var warnings = 0;
    box.onSaveFailure = () => warnings++;
    final blocked = await Directory(file('tmp').path).create();
    await expectLater(box.write('a', 5), throwsA(isA<FileSystemException>()));
    await expectLater(box.write('b', 6), throwsA(isA<FileSystemException>()));
    await box.retryFailedSave();
    expect(warnings, 1);
    await blocked.delete();
    await box.retryFailedSave();
    expect(jsonDecode(await file('gs').readAsString()), {'a': 5, 'b': 6});
    await blocked.create();
    await expectLater(box.remove('a'), throwsA(isA<FileSystemException>()));
    expect(warnings, 2);
  });

  test(
    'a partial file and abandoned lock are never used as the source',
    () async {
      await file('gs').writeAsString('{"key":"saved"}');
      await file('tmp').writeAsString('{"key":"interrupted"}');
      await file('lock').create();
      final box = open();
      expect(await box.initStorage, isTrue);
      expect(box.read('key'), 'saved');
      await box.write('new', 2);
      expect(jsonDecode(await file('gs').readAsString()), {
        'key': 'saved',
        'new': 2,
      });
    },
  );

  test(
    'concurrent engines merge unrelated changes and commit before return',
    () async {
      final a = open();
      final b = open();
      await Future.wait([a.initStorage, b.initStorage]);
      await Future.wait([
        a.write('theme', 'light'),
        b.write('other', true),
        a.write('theme', 'dark'),
      ]);
      expect(jsonDecode(await file('gs').readAsString()), {
        'theme': 'dark',
        'other': true,
      });
      expect(await file('bak').readAsString(), await file('gs').readAsString());
      await a.erase();
      expect(jsonDecode(await file('gs').readAsString()), isEmpty);
      expect(jsonDecode(await file('bak').readAsString()), isEmpty);
    },
  );

  test('an engine that was shut down while it wrote holds nothing', () async {
    final gone = RawReceivePort();
    IsolateNameServer.registerPortWithName(gone.sendPort, file('lock').path);
    gone.close();
    final box = open();
    await box.write('roster', 'mine');
    expect(jsonDecode(await file('gs').readAsString()), {'roster': 'mine'});
    expect(IsolateNameServer.lookupPortByName(file('lock').path), isNull);
  });

  test('a box is left to an engine that is still writing', () async {
    final owner = RawReceivePort((Object? asker) {
      if (asker is SendPort) asker.send(null);
    });
    final path = file('lock').path;
    IsolateNameServer.registerPortWithName(owner.sendPort, path);
    final box = open();
    await expectLater(
      box.write('roster', 'mine'),
      throwsA(isA<FileSystemException>()),
    );
    expect(IsolateNameServer.lookupPortByName(path), owner.sendPort);
    expect(await file('gs').exists(), isFalse);

    IsolateNameServer.removePortNameMapping(path);
    owner.close();
    await box.retryFailedSave();
    expect(jsonDecode(await file('gs').readAsString()), {'roster': 'mine'});
  });

  test('only disposable snapshots can replace two invalid copies', () async {
    const key = 'calendarCache';
    await file('gs', key).writeAsString('broken');
    await file('bak', key).writeAsString('broken');
    final box = open(key);
    expect(await box.initStorage, isTrue);
    await box.write('events', [1]);
    expect(jsonDecode(await file('gs', key).readAsString()), {
      'events': [1],
    });
    expect(await file('bak', key).exists(), isFalse);
  });

  test(
    'oversized cache files are reclaimed without touching user data',
    () async {
      const oversized = 16 * 1024 * 1024 + 1;
      for (final key in [name, 'homeContainer']) {
        for (final suffix in ['gs', 'bak']) {
          final handle = await file(suffix, key).open(mode: FileMode.write);
          await handle.truncate(oversized);
          await handle.close();
        }
      }
      expect(await open('homeContainer').initStorage, isTrue);
      expect(await open().initStorage, isFalse);
      for (final suffix in ['gs', 'bak']) {
        expect(await file(suffix, 'homeContainer').exists(), isFalse);
        expect(await file(suffix).length(), oversized);
      }
    },
  );

  test(
    'takes in what another engine wrote, and keeps its own changes',
    () async {
      final (app, courier) = (open(), open());
      await Future.wait([app.initStorage, courier.initStorage]);
      await app.write('roster', 'old');
      await app.write('mine', 1);
      await app.write('gone', true);
      await courier.refresh();
      expect(courier.read<String>('roster'), 'old');

      await courier.write('roster', 'new');
      await courier.remove('gone');
      expect(app.read<String>('roster'), 'old');
      app.writeInMemory('mine', 2);
      await app.refresh();
      expect(app.read<String>('roster'), 'new');
      expect(app.hasData('gone'), isFalse);
      expect(app.read<int>('mine'), 2);
      await app.save();
      await courier.refresh();
      expect(courier.read<int>('mine'), 2);
      expect(courier.read<String>('roster'), 'new');
    },
  );

  test('keeps what it has where the files cannot be read any more', () async {
    final box = open();
    await box.initStorage;
    await box.write('roster', 'mine');
    await file('gs').writeAsString('{"roster":');
    await file('bak').writeAsString('{"roster":');
    await box.refresh();
    expect(box.read<String>('roster'), 'mine');
  });
}
