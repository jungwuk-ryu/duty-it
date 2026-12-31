import 'dart:async';

import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// How it went to have the camera look for a code.
enum CodeReading {
  /// It does.
  on,

  /// The person does not let the app use it.
  refused,

  /// There is none.
  missing,
}

/// Reads QR codes with the camera on the back of the phone.
class CodeReader {
  CodeReader() {
    _channel.setMethodCallHandler((call) async {
      if (call case MethodCall(method: 'found', arguments: final String text)) {
        onFound?.call(text);
      }
    });
  }

  /// Also what shows what the camera sees.
  static const name = 'com.dutyit.app/code_reader';
  static const _channel = MethodChannel(name);

  /// An Android phone has nothing that reads a code yet.
  static bool get isOffered => defaultTargetPlatform == TargetPlatform.iOS;

  /// Hears of a code again and again for as long as it is before the camera.
  void Function(String text)? onFound;

  bool _isDone = false;

  Future<CodeReading> start() async {
    String? answer;
    try {
      answer = await _channel.invokeMethod<String>('start');
    } on MissingPluginException {
      return CodeReading.missing;
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
    // The person left while they were asked for leave.
    if (_isDone) unawaited(_stop());
    return switch (answer) {
      'reading' => CodeReading.on,
      'refused' => CodeReading.refused,
      _ => CodeReading.missing,
    };
  }

  void dispose() {
    _isDone = true;
    onFound = null;
    _channel.setMethodCallHandler(null);
    unawaited(_stop());
  }

  Future<void> _stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Nothing was on.
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
  }
}
