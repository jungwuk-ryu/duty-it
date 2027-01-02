import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/pictures/square_photo.dart';
import 'package:duty_it/app/core/decor/item_maker.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:flutter_test/flutter_test.dart';

Pixels _photo(int width, int height, int Function(int x, int y) rgb) {
  final photo = Pixels.empty(width, height);
  for (var y = 0, at = 0; y < height; y++) {
    for (var x = 0; x < width; x++, at += 4) {
      final color = rgb(x, y);
      photo.bytes
        ..[at] = color >> 16 & 255
        ..[at + 1] = color >> 8 & 255
        ..[at + 2] = color & 255
        ..[at + 3] = 255;
    }
  }
  return photo;
}

Future<Pixels> _open(Uint8List file) async {
  final image = (await (await ui.instantiateImageCodec(
    file,
  )).getNextFrame()).image;
  final data = await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  return Pixels(
    data!.buffer.asUint8List(),
    width: image.width,
    height: image.height,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  int at(Pixels pixels, int x, int y) {
    final i = (y * pixels.width + x) * 4;
    final [r, g, b, a] = pixels.bytes.sublist(i, i + 4);
    return a << 24 | r << 16 | g << 8 | b;
  }

  test('is the middle of the photo, small and square', () async {
    // Blue on the left, green in the middle, red on the right.
    final wide = _photo(
      1000,
      500,
      (x, _) => x < 250
          ? 0x0000FF
          : x < 750
          ? 0x00FF00
          : 0xFF0000,
    );
    final square = await _open(SquarePhoto.of(wide));
    expect((square.width, square.height), (216, 216));
    for (final (x, y) in [(0, 0), (215, 0), (108, 108), (0, 215), (215, 215)]) {
      expect(at(square, x, y), 0xFF00FF00, reason: '$x, $y');
    }

    final tall = _photo(500, 1000, (_, y) => y < 250 ? 0xFF0000 : 0xFFFFFF);
    expect(at(await _open(SquarePhoto.of(tall)), 100, 0), 0xFFFFFFFF);
  });

  test('a small photo is not blown up', () async {
    final square = await _open(
      SquarePhoto.of(_photo(120, 80, (_, _) => 0x123456)),
    );
    expect((square.width, square.height), (80, 80));
    expect(at(square, 40, 40), 0xFF123456);
  });

  test('one full of grain takes no more room than there is', () async {
    final random = Random(1);
    final noise = _photo(800, 800, (_, _) => random.nextInt(1 << 24));
    final file = SquarePhoto.of(noise);
    expect(file.length, lessThanOrEqualTo(ItemMaker.mostBytes));
    expect((await _open(file)).width, isIn([168, 192, 216]));
  });
}
