import 'package:duty_it/app/services/pictures/photo_album.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('com.dutyit.app/pictures');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  const album = PhotoAlbum();
  final picture = Uint8List.fromList([1, 2, 3]);

  test('hands over the picture, and tells whether it is there', () async {
    Map<Object?, Object?>? handed;
    var answers = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'canSave') return true;
      handed = call.arguments as Map<Object?, Object?>;
      return answers;
    });
    expect(await album.canAdd, isTrue);
    expect(await album.add(picture, name: '듀잇.png'), isTrue);
    expect(handed, {'picture': picture, 'name': '듀잇.png'});
    // The person said no.
    answers = false;
    expect(await album.add(picture, name: '듀잇.png'), isFalse);
  });

  test('a picture that the phone does not take is not there', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'full'),
    );
    expect(await album.add(picture, name: '듀잇.png'), isFalse);
  });

  test('a phone that cannot take one says so', () async {
    expect(await album.canAdd, isFalse);
  });
}
