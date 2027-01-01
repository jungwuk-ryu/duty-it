import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';

/// CacheStore in flutter_cache_manager 3.4.1 can discard an index entry
/// without deleting its file (it deletes a relative path). Count the actual
/// images, including orphans. The manager handles missing files on access.
class ImageCacheMaintenance with WidgetsBindingObserver {
  ImageCacheMaintenance({
    this._temporaryDirectory = getTemporaryDirectory,
    this._now = DateTime.now,
  });

  static const _maxFiles = 200;
  static const _maxBytes = 100 * 1024 * 1024;
  static const _maxAge = Duration(days: 30);
  static const _writeGrace = Duration(minutes: 5);
  static const _interval = Duration(minutes: 30);

  static ImageCacheMaintenance? _observer;

  static void start() {
    if (kIsWeb || _observer != null) return;
    final observer = _observer = ImageCacheMaintenance();
    WidgetsBinding.instance
      ..addObserver(observer)
      ..addPostFrameCallback((_) => unawaited(observer.sweepIfDue()));
  }

  final Future<Directory> Function() _temporaryDirectory;
  final DateTime Function() _now;
  DateTime? _lastSweep;
  bool _running = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      unawaited(sweepIfDue());
    }
  }

  @visibleForTesting
  Future<void> sweepIfDue() async {
    if (kIsWeb || _running) return;
    final now = _now();
    final last = _lastSweep;
    if (last != null &&
        !now.isBefore(last) &&
        now.difference(last) < _interval) {
      return;
    }
    _running = true;
    _lastSweep = now;
    try {
      final temp = await _temporaryDirectory().timeout(
        const Duration(seconds: 5),
      );
      // Old installations can have thousands of entries to stat and sort.
      await compute(_sweep, (temp: temp.path, now: now));
    } catch (error) {
      log('Image cache cleanup unavailable (${error.runtimeType})');
    } finally {
      _running = false;
    }
  }

  static void _sweep(({String temp, DateTime now}) input) {
    final root = Directory('${input.temp}/${DefaultCacheManager.key}');
    bool isDirectory(String path) =>
        FileSystemEntity.typeSync(path, followLinks: false) ==
        FileSystemEntityType.directory;
    bool safeRoot() => isDirectory(input.temp) && isDirectory(root.path);
    if (!Directory(input.temp).isAbsolute || !safeRoot()) return;

    final files = <({File file, FileStat stat})>[];
    for (final entry in root.listSync(followLinks: false)) {
      if (entry is! File) continue;
      final stat = entry.statSync();
      if (stat.type == FileSystemEntityType.file) {
        files.add((file: entry, stat: stat));
      }
    }
    files.sort((a, b) => b.stat.modified.compareTo(a.stat.modified));
    var count = 0;
    var bytes = 0;
    for (final (:file, :stat) in files) {
      final age = input.now.difference(stat.modified);
      if (age <= _maxAge &&
          count < _maxFiles &&
          bytes + stat.size <= _maxBytes) {
        count++;
        bytes += stat.size;
        continue;
      }
      // Downloads write to their final filename. Leave fresh and changing
      // files for a later sweep, even if briefly over budget.
      if (age.abs() < _writeGrace) continue;
      try {
        if (!safeRoot()) return;
        if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file) {
          continue;
        }
        final current = file.statSync();
        if (current.modified != stat.modified || current.size != stat.size) {
          continue;
        }
        file.deleteSync();
      } on FileSystemException {
        // A concurrent cache eviction or download can move the file.
      }
    }
  }
}
