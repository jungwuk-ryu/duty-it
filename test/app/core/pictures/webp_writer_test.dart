import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/webp_writer.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the phone makes of [file].
Future<Pixels> _read(Uint8List file) async {
  final codec = await ui.instantiateImageCodec(file);
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData();
  return Pixels(
    data!.buffer.asUint8List(),
    width: image.width,
    height: image.height,
  );
}

/// The colours as they are kept on the screen.
int _darkened(int part, int alpha) => (part * alpha / 255).round();

Future<void> _expectKept(Pixels picture) async {
  final read = await _read(WebpWriter.write(picture));
  expect((read.width, read.height), (picture.width, picture.height));
  for (var at = 0; at < picture.bytes.length; at += 4) {
    final alpha = picture.bytes[at + 3];
    expect(read.bytes[at + 3], alpha, reason: 'opacity at $at');
    for (var part = 0; part < 3; part++) {
      expect(
        read.bytes[at + part],
        closeTo(
          _darkened(picture.bytes[at + part], alpha),
          alpha == 255 ? 0 : 1,
        ),
        reason: 'part $part at $at',
      );
    }
  }
}

Pixels _picture(int width, int height, int Function(int x, int y) argb) {
  final picture = Pixels.empty(width, height);
  for (var y = 0, at = 0; y < height; y++) {
    for (var x = 0; x < width; x++, at += 4) {
      final color = argb(x, y);
      picture.bytes
        ..[at] = color >> 16 & 255
        ..[at + 1] = color >> 8 & 255
        ..[at + 2] = color & 255
        ..[at + 3] = color >> 24;
    }
  }
  return picture;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a picture of any size comes back as it was', () async {
    for (final (width, height) in [
      (1, 1),
      (1, 40),
      (40, 1),
      (2, 2),
      (15, 17),
      (16, 16),
      (33, 48),
      (130, 71),
    ]) {
      final random = Random(width * 1000 + height);
      await _expectKept(
        _picture(width, height, (_, _) => 0xFF000000 | random.nextInt(1 << 24)),
      );
    }
  });

  test(
    'so does one with every way of being told from its neighbours',
    () async {
      final random = Random(7);
      // Slopes, steps, grain and flat ground next to each other.
      await _expectKept(
        _picture(160, 144, (x, y) {
          final place = x ~/ 16 + y ~/ 16 * 10;
          int part(int shift) {
            final base = switch (place % 7) {
              0 => x * 3,
              1 => y * 2 + shift,
              2 => (x + y) * 2,
              3 => (x - y).abs() * 3,
              4 => x ~/ 5 * 20,
              5 => 128 + random.nextInt(9),
              _ => 200,
            };
            return (base + shift * place) & 255;
          }

          return 0xFF000000 | part(0) << 16 | part(8) << 8 | part(3);
        }),
      );
    },
  );

  test('what is see-through stays so', () async {
    final random = Random(3);
    await _expectKept(
      _picture(90, 60, (x, y) {
        final from = sqrt(pow(x - 45, 2) + pow(y - 30, 2));
        final alpha = ((28 - from) * 20).clamp(0, 255).round();
        return alpha << 24 |
            (120 + random.nextInt(6)) << 16 |
            (x * 2) << 8 |
            y * 3;
      }),
    );
  });

  test('a drawing of a few colours takes hardly any room', () async {
    const colors = [0, 0xFF2B1A10, 0xFFF2B75C, 0xFFFFE9C4, 0xFFD8534A];
    final picture = _picture(32, 32, (x, y) {
      final from = max((x - 16).abs(), (y - 16).abs());
      return colors[from > 12
          ? 0
          : from > 11
          ? 1
          : 2 + (x ~/ 5 + y ~/ 7) % 3];
    });
    await _expectKept(picture);
    expect(WebpWriter.write(picture).length, lessThan(400));
    // One colour all over.
    await _expectKept(_picture(300, 200, (_, _) => 0xFFC63C33));
    await _expectKept(_picture(64, 64, (_, _) => 0));
  });

  test('symbols that hardly ever come do not make a code too long', () async {
    // Each colour comes about twice as often as the next.
    await _expectKept(
      _picture(256, 256, (x, y) {
        final at = y * 256 + x + 1;
        final rare = at.bitLength;
        return 0xFF000000 | (at * 7919 % 65536).bitLength * 9 << 8 | rare * 5;
      }),
    );
  });
}
