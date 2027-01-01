import 'dart:math' as math;

import 'package:duty_it/app/core/pictures/pixels.dart';

/// A closed line on a picture, in its pixels.
typedef CutLine = List<(double x, double y)>;

/// Where a knife goes to cut out what is on a see-through picture.
abstract final class CutLines {
  /// What is next to nothing beside the largest part is not cut out.
  static const _speck = .01;

  /// The lines around every part of [picture], without those of its holes. A
  /// knife rounds what the pixels leave [isSmooth].
  static List<CutLine> around(Pixels picture, {required bool isSmooth}) {
    final Pixels(:width, :height, :bytes) = picture;
    bool holds(int x, int y) =>
        x >= 0 &&
        y >= 0 &&
        x < width &&
        y < height &&
        bytes[(y * width + x) * 4 + 3] > 110;

    // Along each side of a pixel that ends the thing, which stays to the
    // right.
    final across = width + 1;
    final ways = <int, List<int>>{};
    void side(int fromX, int fromY, int toX, int toY) =>
        (ways[fromY * across + fromX] ??= []).add(toY * across + toX);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (!holds(x, y)) continue;
        if (!holds(x, y - 1)) side(x, y, x + 1, y);
        if (!holds(x + 1, y)) side(x + 1, y, x + 1, y + 1);
        if (!holds(x, y + 1)) side(x + 1, y + 1, x, y + 1);
        if (!holds(x - 1, y)) side(x, y + 1, x, y);
      }
    }

    final found = <(double area, CutLine line)>[];
    while (ways.isNotEmpty) {
      final start = ways.keys.first;
      final corners = <int>[];
      var at = start;
      do {
        corners.add(at);
        final next = ways[at]!;
        final to = next.removeLast();
        if (next.isEmpty) ways.remove(at);
        at = to;
      } while (at != start);
      final line = [
        for (final corner in corners)
          ((corner % across).toDouble(), (corner ~/ across).toDouble()),
      ];
      // The line of a hole goes the other way round.
      if (_area(line) case final area when area > 0) found.add((area, line));
    }
    if (found.isEmpty) return const [];
    final largest = found.map((each) => each.$1).reduce(math.max);
    return [
      for (final (area, line) in found)
        if (area >= largest * _speck) isSmooth ? _smooth(line) : line,
    ];
  }

  static double _area(CutLine line) {
    var twice = 0.0;
    var (fromX, fromY) = line.last;
    for (final (x, y) in line) {
      twice += fromX * y - x * fromY;
      (fromX, fromY) = (x, y);
    }
    return twice / 2;
  }

  static const _reach = 3;

  static CutLine _smooth(CutLine line) => [
    for (var i = 0; i < line.length; i += 2)
      () {
        var (x, y) = (0.0, 0.0);
        for (var k = -_reach; k <= _reach; k++) {
          final (nextX, nextY) = line[(i + k) % line.length];
          x += nextX;
          y += nextY;
        }
        return (x / (2 * _reach + 1), y / (2 * _reach + 1));
      }(),
  ];
}
