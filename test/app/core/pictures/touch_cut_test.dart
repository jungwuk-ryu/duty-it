import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/touch_cut.dart';
import 'package:flutter_test/flutter_test.dart';

/// A photo of 320×240 with some grain, and the colour of each place.
Pixels _photo(int Function(int x, int y) colorAt) {
  final random = math.Random(7);
  final photo = Pixels.empty(320, 240);
  for (var y = 0, at = 0; y < 240; y++) {
    for (var x = 0; x < 320; x++, at += 4) {
      final color = colorAt(x, y);
      int grained(int part) => (part + random.nextInt(13) - 6).clamp(0, 255);
      photo.bytes
        ..[at] = grained(color >> 16)
        ..[at + 1] = grained(color >> 8 & 255)
        ..[at + 2] = grained(color & 255)
        ..[at + 3] = 255;
    }
  }
  return photo;
}

bool _isIn(int x, int y, int centerX, int centerY, int wide, int high) {
  final a = (x - centerX) / wide, b = (y - centerY) / high;
  return a * a + b * b < 1;
}

/// How much of the two is the same thing.
double _likeness(CutMask mask, bool Function(int x, int y) isThere) {
  var both = 0, either = 0;
  for (var y = 0; y < mask.height; y++) {
    for (var x = 0; x < mask.width; x++) {
      final a = mask.holds(x, y), b = isThere(x, y);
      if (a && b) both++;
      if (a || b) either++;
    }
  }
  return both / either;
}

void main() {
  // A mug with a dark rim on a table, and a spoon beside it.
  bool isMug(int x, int y) => _isIn(x, y, 130, 120, 62, 70);
  bool isBadge(int x, int y) => _isIn(x, y, 130, 120, 20, 20);
  bool isSpoon(int x, int y) => _isIn(x, y, 262, 150, 14, 58);
  final table = _photo(
    (x, y) => isBadge(x, y)
        ? 0xE8C840
        : isMug(x, y)
        ? (y < 74 ? 0x8C2018 : 0xC84030)
        : isSpoon(x, y)
        ? 0x6A7078
        : y < 90
        ? 0xD8CDB8
        : 0xC4B496,
  );

  test('takes the whole thing wherever on it the finger is', () {
    for (final (x, y) in [(130.0, 150.0), (90.0, 110.0), (150.0, 70.0)]) {
      final mug = TouchCut.at(table, x, y)!;
      expect(_likeness(mug, isMug), greaterThan(.93), reason: '$x, $y');
    }
    final spoon = TouchCut.at(table, 262, 140)!;
    expect(_likeness(spoon, isSpoon), greaterThan(.85));
  });

  test('takes nothing of a plain ground', () {
    final plain = _photo((_, _) => 0xC4B496);
    expect(TouchCut.at(plain, 160, 120), isNull);
    // A finger may slip off the photo.
    expect(TouchCut.at(plain, -4, 900), isNull);
  });

  test('goes on to what is around with another touch', () {
    final badge = CutMask(
      Uint8List.fromList([
        for (var y = 0; y < 240; y++)
          for (var x = 0; x < 320; x++) isBadge(x, y) ? 255 : 0,
      ]),
      width: 320,
      height: 240,
    );
    final mug = TouchCut.at(table, 130, 120, chosen: badge)!;
    expect(_likeness(mug, isMug), greaterThan(.9));
    // Beside what is chosen it starts anew.
    final spoon = TouchCut.at(table, 262, 140, chosen: badge)!;
    expect(_likeness(spoon, isSpoon), greaterThan(.85));
  });
}
