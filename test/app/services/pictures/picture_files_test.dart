import 'dart:io';
import 'dart:typed_data';

import 'package:duty_it/app/services/pictures/picture_files.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late PictureFolder folder;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('pictures');
    folder = PictureFolder('pictures', directory: () async => directory);
  });

  tearDown(() => directory.delete(recursive: true));

  final file = Uint8List.fromList([1, 2, 3]);

  test('gives back what was written', () async {
    expect(await folder.read('abc'), isNull);
    await folder.write('abc', file);
    await folder.write('abc', file);
    expect(await folder.read('abc'), file);
    expect(
      Directory('${directory.path}/pictures')
          .listSync()
          .map((entry) => entry.uri.pathSegments.last),
      ['abc'],
    );
  });

  test('drops what nothing names, but not what has just come', () async {
    // There is no folder yet.
    await folder.keepOnly({});
    for (final name in ['named', 'old', 'new']) {
      await folder.write(name, file);
    }
    final before = DateTime.now().subtract(const Duration(days: 2));
    for (final name in ['named', 'old']) {
      File('${directory.path}/pictures/$name').setLastModifiedSync(before);
    }
    await folder.keepOnly({'named'});
    expect(await folder.read('named'), file);
    expect(await folder.read('new'), file);
    expect(await folder.read('old'), isNull);
  });
}
