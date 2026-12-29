import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:path_provider/path_provider.dart';

/// Keep GetStorage 2.x's filenames and JSON format so upgrades are reversible.
class BoxStorage {
  BoxStorage(this.name, {Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationDocumentsDirectory;

  final String name;
  final Future<Directory> Function() _directory;
  late final Future<String> _base = _directory().then(
    (dir) => '${dir.path}/$name',
  );

  // These boxes contain only reproducible server responses. Never drop
  // preferences or calendar registrations even if they are unreadable.
  bool get _cache => const {
    'homeContainer',
    'calendarCache',
    'eventTypeCatalog',
  }.contains(name);
  static const _maxBytes = 16 * 1024 * 1024;

  /// How often it is tried to get at a box that another engine holds.
  static const _patience = 40;

  Future<Map<String, dynamic>?> _read(File file) async {
    try {
      final length = await file.length();
      // GetStorage created files before writing their first JSON document.
      // An interrupted first launch can leave just empty placeholders. Still
      // check the other copy, and never discard a nonempty damaged document.
      if (length == 0) return null;
      if (length > _maxBytes) {
        if (!_cache) throw StateError('Oversized box');
        throw const FormatException('Oversized box');
      }
      final decoded = jsonDecode(utf8.decode(await file.readAsBytes()));
      if (decoded is! Map<String, dynamic>) {
        // A valid but unfamiliar document may be from a newer app. Do
        // not restore an older map on top of it.
        if (!_cache) throw StateError('Unsupported box format');
        throw const FormatException('Invalid box');
      }
      return decoded;
    } on PathNotFoundException {
      return null;
    }
  }

  Future<Map<String, dynamic>> load() async {
    final base = await _base;
    if (_cache) {
      // Reclaim legacy oversized caches even offline, when there may be
      // no subsequent write. Recheck the size once we own the file.
      for (final suffix in ['gs', 'bak', 'tmp']) {
        final file = File('$base.$suffix');
        if ((await file.stat()).size <= _maxBytes) continue;
        try {
          await _exclusive(base, () async {
            if ((await file.stat()).size > _maxBytes) await file.delete();
          });
        } on FileSystemException {
          // A failed cleanup must not block a read.
        }
      }
    }
    return _load(base);
  }

  Future<Map<String, dynamic>> _load(String base) async {
    var invalid = false;
    for (final suffix in ['gs', 'bak']) {
      try {
        final saved = await _read(File('$base.$suffix'));
        if (saved != null) return saved;
      } on FormatException {
        invalid = true;
      }
    }
    if (invalid && !_cache) throw const FormatException('No readable copy');
    return {};
  }

  /// Foreground and headless engines can both save a box. They must not
  /// share a partial file, or replace unrelated keys from a stale snapshot.
  Future<void> update({
    required bool clear,
    required Map<String, dynamic> values,
    required Set<String> removed,
  }) async {
    final base = await _base;
    await _exclusive(base, () async {
      final next = clear ? <String, dynamic>{} : await _load(base);
      removed.forEach(next.remove);
      next.addAll(values);
      final bytes = JsonUtf8Encoder().convert(next);
      if (bytes.length > _maxBytes) {
        throw const FormatException('Oversized box');
      }

      // ENOSPC or interruption can damage only the staging file.
      final temp = File('$base.tmp');
      try {
        await temp.writeAsBytes(bytes, flush: true);
        await temp.rename('$base.gs');
        try {
          final backup = File('$base.bak');
          if (_cache) {
            // Retire the legacy duplicate after committing the new snapshot.
            if (await backup.exists()) await backup.delete();
          } else {
            await temp.writeAsBytes(bytes, flush: true);
            await temp.rename(backup.path);
          }
        } on FileSystemException {
          // The primary was committed. A previous good backup is still intact.
          log('Could not update the backup of $name');
        }
      } finally {
        await _remove(temp);
      }
    });
  }

  // POSIX locks are per process. Reserve the name in the Flutter VM as well
  // so two engines in the same process cannot enter at once. A suspended
  // writer keeps its lock; process death releases it without stale timeouts.
  // An engine shut down while it wrote cannot give the name back, so whoever
  // holds it has to answer.
  Future<void> _exclusive(String base, Future<void> Function() change) async {
    final path = '$base.lock';
    final port = RawReceivePort((Object? asker) {
      if (asker is SendPort) asker.send(null);
    });
    var unanswered = 0;
    final answers = RawReceivePort((Object? _) => unanswered = 0);
    SendPort? holder;
    var owned = false;
    try {
      for (var attempt = 0; !owned; attempt++) {
        owned = IsolateNameServer.registerPortWithName(port.sendPort, path);
        if (owned) break;
        final now = IsolateNameServer.lookupPortByName(path);
        if (now != holder) unanswered = 0;
        holder = now;
        if (unanswered >= _patience) {
          IsolateNameServer.removePortNameMapping(path);
          unanswered = 0;
          continue;
        }
        if (attempt >= _patience) throw FileSystemException('Box busy', name);
        now?.send(answers.sendPort);
        unanswered++;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      // Always lock the same inode; the data file itself is replaced.
      final handle = await File(path).open(mode: FileMode.append);
      try {
        await handle.lock();
        await change();
      } finally {
        await handle.close();
      }
    } finally {
      if (owned) IsolateNameServer.removePortNameMapping(path);
      port.close();
      answers.close();
    }
  }

  Future<void> _remove(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Already moved, or the directory became inaccessible.
    }
  }
}
