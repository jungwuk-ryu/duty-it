import 'package:duty_it/app/services/duty/picture_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.dutyit.app/pictures');
  const picker = PicturePicker();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <(String, Object?)>[];

  void answer(Object? Function(MethodCall call) with_) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add((call.method, call.arguments));
      return with_(call);
    });
  }

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('hands over what was picked, one picture at a time', () async {
    answer(
      (call) => switch (call.method) {
        'pick' => 2,
        'read' => call.arguments == 0 ? Uint8List.fromList([7]) : null,
        _ => null,
      },
    );
    final loaders = await picker.pick();
    expect(loaders, hasLength(2));
    expect(calls, [('pick', 12)], reason: 'nothing is loaded before its turn');

    expect(await loaders[0](), [7]);
    expect(await loaders[1](), isNull, reason: 'out of reach by now');
    await picker.forget();
    expect(calls.sublist(1), [('read', 0), ('read', 1), ('forget', null)]);
  });

  test('is empty when the person left the picker', () async {
    answer((call) => 0);
    expect(await picker.pick(most: 1), isEmpty);
    expect(calls, [('pick', 1)]);
  });
}
