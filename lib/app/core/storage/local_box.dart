import 'dart:async';
import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:synchronized/synchronized.dart';

import 'box_io.dart' if (dart.library.js_interop) 'box_web.dart';

/// The small JSON maps kept by the app. Reads and changes are synchronous.
/// Await a write when the next action depends on the data being on disk.
class LocalBox {
  factory LocalBox(String name) =>
      _boxes.putIfAbsent(name, () => LocalBox.open(storageFactory(name)));

  @visibleForTesting
  static BoxStorage Function(String) storageFactory = BoxStorage.new;

  static final _boxes = <String, LocalBox>{};
  static Future<bool> init(String name) => LocalBox(name).initStorage;

  @visibleForTesting
  LocalBox.open(
    this._storage, {
    Duration timeout = const Duration(seconds: 4),
  }) {
    initStorage = _open(timeout);
  }

  final BoxStorage _storage;
  late final Future<bool> initStorage;
  bool? _available;
  bool get isAvailable => _available == true;
  bool _failed = false;
  VoidCallback? onSaveFailure;
  final _data = <String, dynamic>{};
  final _dirty = <String>{};
  bool _cleared = false;
  final _lock = Lock();
  Future<void>? _pending;

  Future<bool> _open(Duration timeout) async {
    try {
      final saved = await _storage.load().timeout(timeout);
      // A service may have made a change before startup finished.
      if (!_cleared) {
        for (final entry in saved.entries) {
          if (!_dirty.contains(entry.key)) _data[entry.key] = entry.value;
        }
      }
      return _available = true;
    } catch (error, stack) {
      _report('open', error, stack);
      // Never publish an empty map over data we could not read. The next
      // launch will try again, including after a device unlock.
      return _available = false;
    }
  }

  /// Takes in what another engine of the app has written since this one read
  /// the box. Changes of this one that are not written yet stay.
  Future<void> refresh() => _lock.synchronized(() async {
    if (!isAvailable) return;
    try {
      final saved = await _storage.load();
      if (_cleared) return;
      _data
        ..removeWhere(
          (key, _) => !saved.containsKey(key) && !_dirty.contains(key),
        )
        ..addAll({
          for (final MapEntry(:key, :value) in saved.entries)
            if (!_dirty.contains(key)) key: value,
        });
    } catch (error, stack) {
      _report('refresh', error, stack);
    }
  });

  T? read<T>(String key) {
    final value = _data[key];
    return value is T ? value : null;
  }

  bool hasData(String key) => _data[key] != null;
  Iterable<String> get keys => _data.keys;

  void writeInMemory(String key, dynamic value) {
    _data[key] = value;
    _dirty.add(key);
  }

  Future<void> write(String key, dynamic value) {
    writeInMemory(key, value);
    return save();
  }

  void removeInMemory(String key) {
    _data.remove(key);
    _dirty.add(key);
  }

  Future<void> remove(String key) {
    removeInMemory(key);
    return save();
  }

  Future<void> erase() {
    _data.clear();
    _dirty.clear();
    _cleared = true;
    return save();
  }

  /// Batch changes made in one turn. A subsequent batch waits for the
  /// current one and retries any changes that could not be written before.
  Future<void> save() {
    final pending = _pending;
    if (pending != null) return pending;
    final result = Future.microtask(() => _lock.synchronized(_flush));
    _pending = result;
    // Some callers (theme, analytics counters, etc.) can only use the
    // in-memory value on failure. Observe the error even for those callers
    // without hiding it from callers awaiting the returned future.
    result.onError<Object>((error, stack) {
      _report('save', error, stack);
      if (_failed) return;
      _failed = true;
      onSaveFailure?.call();
    });
    return result;
  }

  /// Retry only if we had a readable snapshot before the failed write.
  /// A failed open may indicate an incompatible or protected file.
  Future<void> retryFailedSave() async {
    if (!isAvailable || !_failed) return;
    await save().catchError((_) {});
  }

  Future<void> _flush() async {
    if (!(_available ?? await initStorage)) {
      _pending = null;
      throw StateError('Local storage is unavailable');
    }
    _pending = null;
    if (_dirty.isEmpty && !_cleared) return;
    final changes = _dirty.toSet();
    final clear = _cleared;
    _dirty.clear();
    _cleared = false;
    try {
      await _storage.update(
        clear: clear,
        values: {
          for (final key in changes)
            if (_data.containsKey(key)) key: _data[key],
        },
        removed: changes.where((key) => !_data.containsKey(key)).toSet(),
      );
      _failed = false;
    } catch (_) {
      _dirty.addAll(changes);
      _cleared |= clear;
      rethrow;
    }
  }

  void _report(String operation, Object error, StackTrace stack) {
    // A parser exception may include private content.
    log(
      'Could not $operation ${_storage.name} (${error.runtimeType})',
      stackTrace: stack,
    );
  }
}
