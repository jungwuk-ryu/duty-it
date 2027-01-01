import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/services/image_cache_maintenance.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mib = 1024 * 1024;
  late DateTime now;
  late Directory temp;
  late Directory root;
  late ImageCacheMaintenance maintenance;

  setUp(() {
    now = DateTime.utc(2026, 12, 20);
    temp = Directory.systemTemp.createTempSync('duit-image-cache-');
    root = Directory('${temp.path}/${DefaultCacheManager.key}')..createSync();
    maintenance = ImageCacheMaintenance(
      temporaryDirectory: () async => temp,
      now: () => now,
    );
  });

  tearDown(() => temp.deleteSync(recursive: true));

  File create(String name, {int bytes = 1, int minutesAgo = 60}) {
    final file = File('${root.path}/$name');
    final handle = file.openSync(mode: FileMode.write);
    try {
      // Sparse files exercise real length checks without large allocations.
      handle.truncateSync(bytes);
    } finally {
      handle.closeSync();
    }
    file.setLastModifiedSync(now.subtract(Duration(minutes: minutesAgo)));
    return file;
  }

  test(
    'expires orphan files without touching other app data or links',
    () async {
      const month = 30 * 24 * 60;
      final old = create('orphan.file', minutesAgo: month + 1);
      final current = create('poster.png', minutesAgo: month);
      final unrelated = File('${temp.path}/unrelated.png')
        ..writeAsStringSync('safe');
      unrelated.setLastModifiedSync(now.subtract(const Duration(days: 45)));
      final nested = Directory('${root.path}/other')..createSync();
      final other = create('other/document', minutesAgo: month + 1);
      final link = Link('${root.path}/linked.png')..createSync(unrelated.path);
      final folderLink = Link('${root.path}/linked')..createSync(nested.path);

      await maintenance.sweepIfDue();

      expect(old.existsSync(), isFalse);
      expect(current.existsSync(), isTrue);
      expect(other.existsSync(), isTrue);
      expect(link.existsSync(), isTrue);
      expect(folderLink.existsSync(), isTrue);
      expect(unrelated.readAsStringSync(), 'safe');
    },
  );

  test('never follows a redirected cache directory', () async {
    final old = create('keep.jpg', minutesAgo: 60 * 24 * 50);
    final renamed = root.renameSync('${temp.path}/other');
    final link = Link(root.path)..createSync(renamed.path);
    await maintenance.sweepIfDue();
    expect(link.existsSync(), isTrue);
    expect(old.existsSync(), isTrue);
  });

  test('skips an alias returned as the temporary directory', () async {
    final old = create('keep.jpg', minutesAgo: 60 * 24 * 50);
    final alias = Link('${temp.path}/alias')..createSync(temp.path);
    await ImageCacheMaintenance(
      temporaryDirectory: () async => Directory(alias.path),
      now: () => now,
    ).sweepIfDue();
    expect(old.existsSync(), isTrue);
  });

  test('keeps the newest 200 images', () async {
    final files = List.generate(
      202,
      (i) => create('$i.jpg', minutesAgo: 10 + i),
    );
    await maintenance.sweepIfDue();
    expect(files.where((file) => file.existsSync()), files.take(200));
  });

  test(
    'rejects oversized files and fits newer images within 100 MiB',
    () async {
      final huge = create('huge', bytes: 101 * mib, minutesAgo: 10);
      final first = create('first', bytes: 80 * mib, minutesAgo: 20);
      final second = create('second', bytes: 20 * mib, minutesAgo: 30);
      final old = create('old', bytes: 1, minutesAgo: 40);
      await maintenance.sweepIfDue();
      expect(huge.existsSync(), isFalse);
      expect(first.existsSync(), isTrue);
      expect(second.existsSync(), isTrue);
      expect(old.existsSync(), isFalse);
    },
  );

  test(
    'spares new downloads and retries after the throttle interval',
    () async {
      final fresh = create('fresh', bytes: 101 * mib, minutesAgo: 1);
      await maintenance.sweepIfDue();
      expect(fresh.existsSync(), isTrue);
      now = now.add(const Duration(minutes: 10));
      await maintenance.sweepIfDue();
      expect(fresh.existsSync(), isTrue);
      now = now.add(const Duration(hours: 1));
      await maintenance.sweepIfDue();
      expect(fresh.existsSync(), isFalse);
    },
  );

  test(
    'lifecycle sweeps do not overlap or propagate plugin failures',
    () async {
      var calls = 0;
      final directory = Completer<Directory>();
      maintenance = ImageCacheMaintenance(
        now: () => now,
        temporaryDirectory: () {
          calls++;
          return directory.future;
        },
      );
      final running = maintenance.sweepIfDue();
      now = now.add(const Duration(hours: 1));
      maintenance.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(calls, 1);
      directory.completeError(StateError('plugin unavailable'));
      await running;
      maintenance.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(calls, 2);
      await maintenance.sweepIfDue();
      expect(calls, 2);
    },
  );
}
