import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/services/pictures/thing_finder.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.dutyit.app/pictures');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final photo = Pixels(Uint8List(3 * 2 * 4), width: 3, height: 2);

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('has the phone find what stands out on a photo', () async {
    late MethodCall asked;
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked = call;
      return [
        {
          'mask': Uint8List.fromList([255, 255, 0, 255, 0, 0]),
          'names': ['tableware', 'drink', 'coffee'],
        },
        {
          'mask': Uint8List.fromList([0, 0, 0, 0, 0, 255]),
          'names': <String>[],
        },
      ];
    });
    final things = (await const ThingFinder().find(photo))!;
    expect([for (final thing in things) thing.name], ['커피', null]);
    expect(things.first.mask.holds(0, 1), isTrue);
    expect(things.first.mask.holds(2, 1), isFalse);
    expect(things.last.mask.holds(2, 1), isTrue);

    expect(asked.method, 'findThings');
    final {
      'pixels': pixels as Uint8List,
      'width': width as int,
      'height': height as int,
    } = asked.arguments as Map<Object?, Object?>;
    expect((pixels.length, width, height), (24, 3, 2));
  });

  test('knows whether the phone finds things at all', () async {
    expect(await const ThingFinder().canFind, isFalse);
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'canFindThings',
    );
    expect(await const ThingFinder().canFind, isTrue);
  });

  test('has the phone tell papers', () async {
    bool? answer = true;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'isPaper' ? answer : null,
    );
    expect(await const ThingFinder().isPaper(photo), isTrue);
    answer = false;
    expect(await const ThingFinder().isPaper(photo), isFalse);
    answer = null;
    expect(await const ThingFinder().isPaper(photo), isNull);
  });

  test('knows of nothing where the phone cannot look', () async {
    expect(await const ThingFinder().find(photo), isNull);
    expect(await const ThingFinder().isPaper(photo), isNull);
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await const ThingFinder().find(photo), isNull);
  });
}
