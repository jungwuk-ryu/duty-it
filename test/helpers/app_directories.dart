import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');

/// Answers path_provider with one temporary folder for the whole test file.
///
/// `flutter_test_config.dart` installs this for every file on the test
/// binding, so a test needs no path_provider mock of its own.
///
/// GetStorage keeps working after `write` and `erase` return: its flush, and a
/// backup write that nothing awaits, look the folder up through path_provider
/// again, and a box opened in passing starts loading in the background. If a
/// teardown removes this mock or deletes the folder first, that late work
/// fails with a MissingPluginException charged to a test that already passed.
/// So the mock lasts until the test isolate exits, and the folder is left to
/// the system's temp cleanup.
///
/// Each test file runs in its own isolate and gets its own folder, so files
/// running in parallel never contend for the same box file.
void mockAppDirectories() {
  Directory? folder;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_pathProvider, (_) async {
        folder ??= Directory.systemTemp.createTempSync('duit-test-');
        return folder!.path;
      });
}
