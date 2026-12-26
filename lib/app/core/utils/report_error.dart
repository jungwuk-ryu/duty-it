import 'dart:developer';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';

/// Reporting a failure must work even while Firebase itself is unavailable.
Future<void> reportError(
  Object error,
  StackTrace? stack, {
  bool fatal = false,
}) async {
  try {
    await FirebaseCrashlytics.instance.recordError(error, stack, fatal: fatal);
  } catch (_) {
    // In particular, avoid feeding a failing plugin back into onError.
    log('Could not report ${error.runtimeType}', stackTrace: stack);
  }
}
