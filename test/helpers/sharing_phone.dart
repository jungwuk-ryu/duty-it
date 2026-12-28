import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The phone's share sheet and clipboard: what was shared, and what was copied.
class SharingPhone {
  SharingPhone(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger
      ..setMockMethodCallHandler(_sharing, (call) async {
        shared.add((call.arguments as Map)['text'] as String);
        return takes ? 'com.example.chat' : '';
      })
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(_sharing, null)
        ..setMockMethodCallHandler(SystemChannels.platform, null);
    });
  }

  static const _sharing = MethodChannel('dev.fluttercommunity.plus/share');

  final shared = <String>[];
  final copied = <String>[];

  /// Whether an app is picked in the share sheet.
  bool takes = true;
}
