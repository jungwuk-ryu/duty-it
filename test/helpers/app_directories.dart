import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/storage/box_io.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider/path_provider.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');

/// Answers path_provider with one temporary folder for the whole test file.
///
/// `flutter_test_config.dart` installs this for every file on the test
/// binding, so a test needs no path_provider mock of its own.
///
/// Each test file runs in its own isolate and gets its own folder, so files
/// running in parallel never contend for the same box file.
void mockAppDirectories() {
  LocalBox.storageFactory = _MemoryStorage.new;
  Directory? folder;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_pathProvider, (_) async {
        folder ??= Directory.systemTemp.createTempSync('duit-test-');
        return folder!.path;
      });
}

/// Real filesystem callbacks cannot finish on a widget test's fake clock.
/// Still exercise the platform directory lookup and serialization. Storage
/// and registration I/O tests open explicit BoxStorage instances instead.
class _MemoryStorage extends BoxStorage {
  _MemoryStorage(super.name);

  final _data = <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> load() async {
    await getApplicationDocumentsDirectory();
    return {..._data};
  }

  @override
  Future<void> update({
    required bool clear,
    required Map<String, dynamic> values,
    required Set<String> removed,
  }) async {
    if (clear) _data.clear();
    removed.forEach(_data.remove);
    _data.addAll(jsonDecode(jsonEncode(values)) as Map<String, dynamic>);
  }
}
