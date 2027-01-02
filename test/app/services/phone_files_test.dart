import 'package:duty_it/app/services/phone_files.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('com.dutyit.app/files');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  const files = PhoneFiles();
  final content = Uint8List.fromList([1, 2, 3]);
  Future<bool?> add() =>
      files.add(content, name: '듀잇.pdf', type: 'application/pdf');

  test('hands over the file, and tells whether it is there', () async {
    Map<Object?, Object?>? handed;
    bool? answers = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'canSave') return true;
      handed = call.arguments as Map<Object?, Object?>;
      return answers;
    });
    expect(await files.canAdd, isTrue);
    expect(await add(), isTrue);
    expect(handed, {
      'content': content,
      'name': '듀잇.pdf',
      'type': 'application/pdf',
    });
    // The person left without saying where to.
    answers = null;
    expect(await add(), isNull);
  });

  test('a file that the phone does not take is not there', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'full'),
    );
    expect(await add(), isFalse);
  });

  test('a phone that cannot take one says so', () async {
    expect(await files.canAdd, isFalse);
  });
}
