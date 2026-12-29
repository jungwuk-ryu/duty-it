import 'dart:typed_data';

import 'package:duty_it/app/services/diary/diary_safe.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.dutyit.app/safe');
  const safe = DiarySafe();
  String? kept;

  setUp(() {
    kept = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'keep':
              kept = call.arguments as String;
            case 'drop':
              kept = null;
            case 'read':
              return kept;
          }
          return null;
        });
  });

  test('gives back the key that was put in', () async {
    expect(await safe.read(), isNull);
    final bytes = Uint8List.fromList([
      for (var i = 0; i < 32; i++) i * 7 % 256,
    ]);
    await safe.keep((vaultId: '0f8fad5b-d9cb', bytes: bytes));
    final (:vaultId, bytes: found) = (await safe.read())!;
    expect(vaultId, '0f8fad5b-d9cb');
    expect(found, bytes);
    await safe.drop();
    expect(await safe.read(), isNull);
  });

  test('takes nothing else for a key', () async {
    for (final text in ['', 'key', 'a:not base64!']) {
      kept = text;
      expect(await safe.read(), isNull, reason: text);
    }
  });
}
