import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/services/duty/text_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.dutyit.app/pictures');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final picture = CaptureImage(Uint8List(3 * 2 * 4), width: 3, height: 2);

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('has the phone read a picture', () async {
    late MethodCall asked;
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked = call;
      return [
        {
          'text': '강예린',
          'left': 1.4,
          'top': 0.0,
          'right': 2.6,
          'bottom': 2.0,
          'sure': true,
        },
        {
          'text': '한지수',
          'left': 0.0,
          'top': 1.0,
          'right': 1.0,
          'bottom': 2.0,
          'sure': false,
        },
      ];
    });
    final found = (await const TextReader().read(picture))!;
    expect(
      [for (final text in found) (text.text, text.isSure)],
      [('강예린', true), ('한지수', false)],
    );
    final box = found.first.box;
    expect((box.left, box.top, box.right, box.bottom), (1, 0, 3, 2));

    expect(asked.method, 'readText');
    final {
      'pixels': pixels as Uint8List,
      'width': width as int,
      'height': height as int,
    } = asked.arguments
        as Map<Object?, Object?>;
    expect((pixels.length, width, height), (24, 3, 2));
  });

  test('finds nothing out where the phone cannot read', () async {
    expect(await const TextReader().read(picture), isNull);
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await const TextReader().read(picture), isNull);
  });
}
