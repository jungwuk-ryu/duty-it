import 'dart:async';

import 'package:flutter/foundation.dart';

import 'helpers/app_directories.dart';

/// Runs before each test file's tests, once its `main` has declared them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await testMain();
  // Only for files that started the test binding: starting it here would
  // answer every HttpClient request with a 400, which breaks the files that
  // talk to a local server.
  if (BindingBase.debugBindingType() != null) mockAppDirectories();
}
