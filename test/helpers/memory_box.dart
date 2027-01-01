import 'dart:convert';

import 'package:duty_it/app/core/storage/box_io.dart';

/// What a [LocalBox] keeps, read back the way a file would give it.
class MemoryStorage extends BoxStorage {
  MemoryStorage() : super('memory');

  Map<String, dynamic> saved = {};

  /// Whether it can be read. The device may still be locked.
  bool isReadable = true;

  @override
  Future<Map<String, dynamic>> load() async =>
      isReadable ? {...saved} : throw StateError('locked');

  @override
  Future<void> update({
    required bool clear,
    required Map<String, dynamic> values,
    required Set<String> removed,
  }) async {
    if (clear) saved.clear();
    removed.forEach(saved.remove);
    saved.addAll(jsonDecode(jsonEncode(values)) as Map<String, dynamic>);
  }
}
