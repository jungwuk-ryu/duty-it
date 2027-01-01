import 'dart:math';

import 'package:duty_it/app/core/pictures/grid_cut.dart';
import 'package:flutter_test/flutter_test.dart';

/// A grid small enough to try every way to part it.
class _Grid {
  _Grid(this.width, this.height, Random random)
    : leanings = [
        for (var i = 0; i < width * height; i++) random.nextInt(41) - 20,
      ] {
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        for (final way in [4, 5, 6, 7]) {
          final (dx, dy) = GridCut.ways[way];
          if (x + dx < 0 || x + dx >= width || y + dy >= height) continue;
          pairs.add((
            x,
            y,
            way,
            random.nextInt(4) == 0 ? 0 : random.nextInt(15),
          ));
        }
      }
    }
  }

  final int width;
  final int height;
  final List<int> leanings;
  final pairs = <(int x, int y, int way, int price)>[];

  int costOf(bool Function(int at) isIn) {
    var cost = 0;
    for (final (at, lean) in leanings.indexed) {
      if (lean > 0 && !isIn(at)) cost += lean;
      if (lean < 0 && isIn(at)) cost -= lean;
    }
    for (final (x, y, way, price) in pairs) {
      final (dx, dy) = GridCut.ways[way];
      if (isIn(y * width + x) != isIn((y + dy) * width + x + dx)) cost += price;
    }
    return cost;
  }

  int get least => [
    for (var parting = 0; parting < 1 << width * height; parting++)
      costOf((at) => parting >> at & 1 == 1),
  ].reduce(min);

  int get found {
    final cut = GridCut(width, height);
    for (final (at, lean) in leanings.indexed) {
      cut.lean(at % width, at ~/ width, lean);
    }
    for (final (x, y, way, price) in pairs) {
      cut.join(x, y, way, price);
    }
    final isIn = cut.solve();
    return costOf((at) => isIn[at] == 1);
  }
}

void main() {
  test('no other way to part the pixels costs less', () {
    final random = Random(11);
    for (final (width, height) in [(1, 1), (3, 1), (1, 5), (3, 3), (4, 3)]) {
      for (var round = 0; round < 40; round++) {
        final grid = _Grid(width, height, random);
        expect(grid.found, grid.least, reason: '$width x $height, $round');
      }
    }
  });

  test('a large grid holds together where nothing leans', () {
    final cut = GridCut(120, 90);
    for (var y = 0; y < 90; y++) {
      for (var x = 0; x < 120; x++) {
        for (final way in [4, 5, 6, 7]) {
          final (dx, dy) = GridCut.ways[way];
          if (x + dx < 0 || x + dx >= 120 || y + dy >= 90) continue;
          // One seam, between the 69th and the 70th column.
          final isSeam = (x < 70) != (x + dx < 70);
          cut.join(x, y, way, isSeam ? 1 : 1000);
        }
      }
    }
    cut
      ..lean(3, 40, 100000)
      ..lean(110, 8, -100000);
    final isIn = cut.solve();
    expect(isIn.where((each) => each == 1), hasLength(70 * 90));
    expect((isIn[45 * 120 + 69], isIn[45 * 120 + 70]), (1, 0));
  });
}
