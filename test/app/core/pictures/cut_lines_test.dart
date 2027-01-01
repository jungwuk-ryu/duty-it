import 'dart:math';

import 'package:duty_it/app/core/pictures/cut_lines.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:flutter_test/flutter_test.dart';

Pixels _shape(int width, int height, bool Function(int x, int y) holds) {
  final picture = Pixels.empty(width, height);
  for (var y = 0, at = 3; y < height; y++) {
    for (var x = 0; x < width; x++, at += 4) {
      if (holds(x, y)) picture.bytes[at] = 255;
    }
  }
  return picture;
}

void main() {
  test('follows the pixels of a square', () {
    final square = _shape(8, 8, (x, y) => x >= 2 && x < 6 && y >= 1 && y < 5);
    final [line] = CutLines.around(square, isSmooth: false);
    expect(line, hasLength(16));
    expect(line, containsAll([(2, 1), (6, 1), (6, 5), (2, 5)]));
  });

  test('a smooth line stays close to the edge of a ball', () {
    final ball = _shape(
      120,
      100,
      (x, y) => pow(x - 59.5, 2) + pow(y - 49.5, 2) < 40 * 40,
    );
    final [line] = CutLines.around(ball, isSmooth: true);
    for (final (x, y) in line) {
      expect(sqrt(pow(x - 60, 2) + pow(y - 50, 2)), closeTo(40, 1));
    }
  });

  test('goes around every part, but not around holes and specks', () {
    final parts = _shape(100, 40, (x, y) {
      final isHole = x >= 10 && x < 20 && y >= 10 && y < 20;
      return x < 30 && y < 30 && !isHole ||
          x >= 60 && x < 80 && y < 30 ||
          x == 90 && y == 35;
    });
    expect(CutLines.around(parts, isSmooth: false), hasLength(2));
  });

  test('parts that only touch at a corner come to an end', () {
    final pair = _shape(20, 20, (x, y) => x < 10 == y < 10);
    final lines = CutLines.around(pair, isSmooth: false);
    expect(lines.expand((line) => line), hasLength(80));
  });

  test('around nothing there is no line', () {
    expect(
      CutLines.around(_shape(9, 9, (_, _) => false), isSmooth: true),
      isEmpty,
    );
  });
}
