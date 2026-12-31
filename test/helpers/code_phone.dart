import 'dart:async';

import 'package:duty_it/app/services/code_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// An iPhone whose camera sees what a test holds before it.
class CodePhone {
  CodePhone(this._tester) {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    _messenger
      ..setMockMethodCallHandler(_channel, (call) async {
        asked.add(call.method);
        return call.method == 'start' ? answer : null;
      })
      // What the camera sees is drawn by the phone.
      ..setMockMethodCallHandler(SystemChannels.platform_views, (_) async {
        return null;
      });
  }

  final WidgetTester _tester;
  static const _channel = MethodChannel(CodeReader.name);

  TestDefaultBinaryMessenger get _messenger =>
      _tester.binding.defaultBinaryMessenger;

  /// How the phone answers when the camera is asked for.
  String answer = 'reading';
  final asked = <String>[];

  /// Holds a code with [text] before the camera.
  Future<void> sees(String text) async {
    unawaited(
      _messenger.handlePlatformMessage(
        CodeReader.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall('found', text)),
        (_) {},
      ),
    );
    await _tester.pumpAndSettle();
  }

  /// To be called before the test ends, which looks after what it left.
  void putAway() {
    debugDefaultTargetPlatformOverride = null;
    _messenger
      ..setMockMethodCallHandler(_channel, null)
      ..setMockMethodCallHandler(SystemChannels.platform_views, null);
  }
}
