import 'dart:math';
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/outline_cut.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:flutter_test/flutter_test.dart';

CutMask _mask(int width, int height, bool Function(int x, int y) holds) =>
    CutMask(
      Uint8List.fromList([
        for (var y = 0; y < height; y++)
          for (var x = 0; x < width; x++) holds(x, y) ? 255 : 0,
      ]),
      width: width,
      height: height,
    );

bool _inCircle(int x, int y, double cx, double cy, double r) =>
    pow(x + .5 - cx, 2) + pow(y + .5 - cy, 2) < r * r;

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

/// How much two masks are the same: what both hold of what either does.
double _likeness(CutMask a, CutMask b) {
  var both = 0;
  var either = 0;
  for (var i = 0; i < a.parts.length; i++) {
    final (inA, inB) = (a.parts[i] > 127, b.parts[i] > 127);
    if (inA && inB) both++;
    if (inA || inB) either++;
  }
  return both / either;
}

List<(double, double)> _ring(double cx, double cy, double r, {int seed = 1}) {
  final random = Random(seed);
  return [
    for (var k = 0; k < 40; k++)
      (
        cx + (r + random.nextInt(9)) * cos(k * pi / 20),
        cy + (r + random.nextInt(9)) * sin(k * pi / 20),
      ),
  ];
}

void main() {
  final cup = _mask(200, 150, (x, y) => _inCircle(x, y, 70, 75, 30));
  final saucer = _mask(
    200,
    150,
    (x, y) => _inCircle(x, y, 70, 75, 48) && !_inCircle(x, y, 70, 75, 31),
  );
  final spoon = _mask(200, 150, (x, y) => x > 150 && x < 160 && y > 20);

  test('knows where a thing is and what is beside it', () {
    expect(cup.holds(70, 75), isTrue);
    expect(cup.holds(110, 75), isFalse);
    expect(cup.holds(-1, 500), isFalse);
    expect(cup.isNear(103, 75, 5), isTrue);
    expect(cup.isNear(110, 75, 5), isFalse);
    expect(cup.touches(saucer, reach: 3), isTrue);
    expect(saucer.touches(cup, reach: 3), isTrue);
    expect(cup.touches(spoon, reach: 3), isFalse);
    expect(CutMask.joined([cup, saucer]).size, cup.size + saucer.size);
    final box = cup.bounds!;
    expect((box.left, box.top, box.width, box.height), (40, 45, 60, 60));
  });

  test('leaves no seam between two that share an edge', () {
    CutMask of(List<int> parts) =>
        CutMask(Uint8List.fromList(parts), width: 4, height: 1);
    final joined = CutMask.joined([
      of([255, 128, 0, 0]),
      of([0, 127, 255, 90]),
    ]);
    expect(joined.parts, [255, 255, 255, 90]);
  });

  test('cuts it out into the middle of a square', () {
    final photo = _photo(
      200,
      150,
      (x, y) => _inCircle(x, y, 70, 75, 30) ? 0xC04020 : 0x2040F0,
    );
    final cut = cup.cutOut(photo, side: 100, margin: 10)!;
    int alphaAt(int x, int y) => cut.bytes[(y * 100 + x) * 4 + 3];
    expect(alphaAt(50, 50), 255);
    expect(alphaAt(12, 50), greaterThan(200));
    expect(alphaAt(7, 50), 0);
    expect(alphaAt(17, 17), 0);
    // Nothing of what was behind is left at the edge.
    for (var at = 0; at < cut.bytes.length; at += 4) {
      if (cut.bytes[at + 3] == 0) continue;
      expect(cut.bytes[at], closeTo(0xC0, 1));
      expect(cut.bytes[at + 2], closeTo(0x20, 1));
    }
    final nothing = _mask(20, 20, (_, _) => false);
    expect(nothing.cutOut(Pixels.empty(20, 20), side: 40, margin: 2), isNull);
  });

  group('a line drawn around it', () {
    final random = Random(5);
    int grain(int color, int much) {
      int part(int shift) =>
          ((color >> shift & 255) + random.nextInt(much * 2 + 1) - much).clamp(
            0,
            255,
          );
      return part(16) << 16 | part(8) << 8 | part(0);
    }

    // Something red with a dark spot, on a table with light falling on it.
    bool holds(int x, int y) =>
        _inCircle(x, y, 160, 120, 52) ||
        (x - 160).abs() < 18 && y > 40 && y < 120;
    final thing = _mask(320, 240, holds);
    final photo = _photo(
      320,
      240,
      (x, y) => holds(x, y)
          ? grain(_inCircle(x, y, 150, 130, 14) ? 0x402018 : 0xD05038, 10)
          : grain(0x9A8468 + (x ~/ 8 << 16 | x ~/ 8 << 8 | x ~/ 8), 10),
    );

    test('snaps to the thing', () {
      final found = OutlineCut.snapped(photo, _ring(158, 108, 82))!;
      expect(_likeness(found, thing), greaterThan(.97));
      // What is meant is what the line says.
      final drawn = OutlineCut.drawn(
        _ring(158, 108, 82),
        width: 320,
        height: 240,
      )!;
      expect(drawn.size, greaterThan(thing.size * 1.8));
      expect(drawn.holds(158, 108), isTrue);
    });

    test('takes all of it where nothing stands out', () {
      final plain = _photo(320, 240, (_, _) => grain(0x808080, 4));
      final found = OutlineCut.snapped(plain, _ring(160, 120, 60))!;
      final drawn = OutlineCut.drawn(
        _ring(160, 120, 60),
        width: 320,
        height: 240,
      )!;
      expect(_likeness(found, drawn), greaterThan(.9));
    });

    test('goes on past the edge of the photo', () {
      final wall = _mask(320, 240, (x, y) => y > 150);
      final photo = _photo(
        320,
        240,
        (x, y) => grain(y > 150 ? 0x3060C0 : 0xE8E0D0, 8),
      );
      final found = OutlineCut.snapped(photo, [
        (3, 236), (3, 190), (3, 140), (80, 132), (160, 138), (240, 130), //
        (317, 140), (317, 190), (317, 236), (160, 236),
      ])!;
      expect(_likeness(found, wall), greaterThan(.97));
      expect(found.holds(0, 239), isTrue);
      expect(found.holds(319, 200), isTrue);
    });

    test('has to go around something', () {
      expect(OutlineCut.drawn([(5, 5)], width: 320, height: 240), isNull);
      expect(OutlineCut.snapped(photo, [(5, 5), (6, 5), (6, 6)]), isNull);
      // There and back again.
      expect(
        OutlineCut.snapped(photo, [(50, 50), (150, 50), (50, 50.5)]),
        isNull,
      );
    });
  });
}
