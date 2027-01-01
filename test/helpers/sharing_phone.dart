import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The phone's share sheet and clipboard: what was shared, as words or as files,
/// and what was copied.
class SharingPhone {
  SharingPhone(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger
      ..setMockMethodCallHandler(_sharing, (call) async {
        final it = call.arguments as Map;
        if (it['paths'] case final List<Object?> paths) {
          final path = paths.single! as String;
          files.add((
            path: path,
            name: path.split('/').last,
            subject: it['subject'] as String?,
            type: (it['mimeTypes'] as List<Object?>).single! as String,
            // It may be gone once the sheet is closed.
            content: File(path).readAsBytesSync(),
          ));
        } else {
          shared.add(it['text'] as String);
        }
        return takes ? 'com.example.chat' : '';
      })
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        if (call.method == 'Clipboard.getData') {
          return copied.isEmpty ? null : {'text': copied.last};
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
  final files =
      <
        ({
          String path,
          String name,
          String? subject,
          String type,
          Uint8List content,
        })
      >[];
  final copied = <String>[];

  /// Whether an app is picked in the share sheet.
  bool takes = true;
}
