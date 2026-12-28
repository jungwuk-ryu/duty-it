import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/grid_cut.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';

/// Finds the thing somebody drew a line around on a photo, with nothing but
/// the colours to go by.
///
/// What is outside of the line shows how the ground looks. What is inside and
/// does not look like that is the thing, and its edge runs where the colours
/// change. After Rother, Kolmogorov and Blake, "GrabCut".
abstract final class OutlineCut {
  /// How large the part of the photo is that is looked at: about as large as
  /// the picture that is made of it.
  static const _side = 256;

  /// Just what is inside of [outline], whose places are pixels of the photo.
  /// Null where that is next to nothing.
  static CutMask? drawn(
    List<(double x, double y)> outline, {
    required int width,
    required int height,
  }) {
    final path = _even(outline);
    if (path == null) return null;
    // Where the thing goes on beyond the photo the line runs along its edge,
    // and all up to there is meant.
    final reach = math.max(width, height) * .03;
    double pastEdge(double at, int size) => at < reach
        ? -reach
        : at > size - reach
        ? size + reach
        : at;
    final parts = _filled(
      [for (final (x, y) in path) (pastEdge(x, width), pastEdge(y, height))],
      width,
      height,
    );
    final mask = CutMask(parts, width: width, height: height);
    return mask.size < _leastSize(width, height) ? null : mask;
  }

  /// The thing inside of [outline]. Where none can be told from its ground it
  /// is all that is inside.
  static CutMask? snapped(Pixels photo, List<(double x, double y)> outline) {
    final Pixels(:width, :height) = photo;
    final whole = drawn(outline, width: width, height: height);
    final box = whole?.bounds;
    if (whole == null || box == null) return null;
    final room = math.max(8, math.max(box.width, box.height) * 14 ~/ 100);
    final around = PixelBox(
      math.max(0, box.left - room),
      math.max(0, box.top - room),
      math.min(width, box.right + room),
      math.min(height, box.bottom + room),
    );
    final small = _Small.of(photo, whole, around, _side);
    final isIn = small.part();
    if (isIn == null) return whole;
    final parts = small.enlarged(isIn, photo);
    final mask = CutMask(parts, width: width, height: height);
    return mask.size < _leastSize(width, height) ? whole : mask;
  }

  static int _leastSize(int width, int height) => width * height ~/ 2000;

  /// The line in even steps and without the shaking of a hand.
  static List<(double, double)>? _even(List<(double x, double y)> outline) {
    if (outline.length < 3) return null;
    final closed = [...outline, outline.first];
    var length = 0.0;
    double gap(int i) {
      final (x, y) = closed[i];
      final (u, v) = closed[i + 1];
      return math.sqrt((u - x) * (u - x) + (v - y) * (v - y));
    }

    for (var i = 0; i < outline.length; i++) {
      length += gap(i);
    }
    if (length < 12) return null;
    const count = 180;
    final step = length / count;
    final steps = <(double, double)>[];
    var passed = 0.0;
    for (var i = 0; i < outline.length; i++) {
      final along = gap(i);
      final (x, y) = closed[i];
      final (u, v) = closed[i + 1];
      while (steps.length < count && steps.length * step <= passed + along) {
        final t = along == 0 ? 0 : (steps.length * step - passed) / along;
        steps.add((x + (u - x) * t, y + (v - y) * t));
      }
      passed += along;
    }
    final n = steps.length;
    return [
      for (var i = 0; i < n; i++)
        () {
          var x = 0.0, y = 0.0;
          for (var j = -2; j <= 2; j++) {
            final (u, v) = steps[(i + j + n) % n];
            x += u / 5;
            y += v / 5;
          }
          return (x, y);
        }(),
    ];
  }

  /// All that the line goes around, with soft edges.
  static Uint8List _filled(List<(double, double)> path, int width, int height) {
    const fine = 4;
    final parts = Uint8List(width * height);
    final line = Float32List(width);
    for (var y = 0; y < height; y++) {
      line.fillRange(0, width, 0);
      var isEmpty = true;
      for (var part = 0; part < fine; part++) {
        final at = y + (part + .5) / fine;
        // Where the path crosses this height, and whether it goes down there.
        final crossings = <(double, int)>[];
        for (var i = 0; i < path.length; i++) {
          final (x0, y0) = path[i];
          final (x1, y1) = path[(i + 1) % path.length];
          if (y0 <= at == y1 <= at) continue;
          crossings.add((
            x0 + (at - y0) * (x1 - x0) / (y1 - y0),
            y1 > y0 ? 1 : -1,
          ));
        }
        crossings.sort((a, b) => a.$1.compareTo(b.$1));
        var turns = 0;
        for (var i = 0; i + 1 < crossings.length; i++) {
          turns += crossings[i].$2;
          // A line that crosses itself still goes around both parts.
          if (turns == 0) continue;
          final from = crossings[i].$1.clamp(0.0, width.toDouble());
          final to = crossings[i + 1].$1.clamp(0.0, width.toDouble());
          for (var x = from.floor(); x < to; x++) {
            line[x] += math.min(x + 1, to) - math.max(x, from);
            isEmpty = false;
          }
        }
      }
      if (isEmpty) continue;
      for (var x = 0; x < width; x++) {
        parts[y * width + x] = (line[x] * 255 / fine).round().clamp(0, 255);
      }
    }
    return parts;
  }
}

/// The part of a photo around a line that was drawn on it, made small.
class _Small {
  _Small._(this.box, this.width, this.height, this.colors, this.inside);

  factory _Small.of(Pixels photo, CutMask drawn, PixelBox box, int side) {
    final scale = math.min(1.0, side / math.max(box.width, box.height));
    final width = math.max(1, (box.width * scale).round());
    final height = math.max(1, (box.height * scale).round());
    final colors = Float32List(width * height * 3);
    final inside = Float32List(width * height);
    for (var y = 0, i = 0; y < height; y++) {
      final top = box.top + y * box.height ~/ height;
      final bottom = math.max(
        top + 1,
        box.top + (y + 1) * box.height ~/ height,
      );
      for (var x = 0; x < width; x++, i++) {
        final left = box.left + x * box.width ~/ width;
        final right = math.max(
          left + 1,
          box.left + (x + 1) * box.width ~/ width,
        );
        var r = 0, g = 0, b = 0, part = 0;
        for (var v = top; v < bottom; v++) {
          for (var u = left; u < right; u++) {
            final at = v * photo.width + u;
            r += photo.bytes[at * 4];
            g += photo.bytes[at * 4 + 1];
            b += photo.bytes[at * 4 + 2];
            part += drawn.parts[at];
          }
        }
        final n = (right - left) * (bottom - top);
        colors[i * 3] = r / n;
        colors[i * 3 + 1] = g / n;
        colors[i * 3 + 2] = b / n;
        inside[i] = part / n / 255;
      }
    }
    return _Small._(box, width, height, colors, inside);
  }

  final PixelBox box;
  final int width;
  final int height;

  /// Red, green and blue of each pixel.
  final Float32List colors;

  /// How much of each pixel is inside of the line.
  final Float32List inside;

  static const _rounds = 5;

  /// What parting two neighbours of the same colour costs.
  static const _hold = 50.0;

  /// Prices are whole numbers, this many to one.
  static const _fine = 64;

  /// 1 for each pixel of the thing. Null where nothing stands out.
  Uint8List? part() {
    final count = width * height;
    var isIn = Uint8List(count);
    var insides = 0;
    for (var i = 0; i < count; i++) {
      if (inside[i] <= .5) continue;
      isIn[i] = 1;
      insides++;
    }
    // Without any ground in sight there is nothing to tell it from.
    if (insides < 60 || count - insides < 60) return null;

    final prices = _prices();
    for (var round = 0; round < _rounds; round++) {
      final thing = _Shades.of(colors, isIn, 1);
      final ground = _Shades.of(colors, isIn, 0);
      final cut = GridCut(width, height);
      for (var y = 0, i = 0; y < height; y++) {
        for (var x = 0; x < width; x++, i++) {
          if (inside[i] <= .5) {
            cut.lean(x, y, -_never);
          } else {
            final lean =
                ground.strangenessOf(colors, i) -
                thing.strangenessOf(colors, i);
            cut.lean(x, y, (lean.clamp(-_most, _most) * _fine).round());
          }
          for (final (k, way) in const [4, 5, 6, 7].indexed) {
            final (dx, dy) = GridCut.ways[way];
            if (x + dx < 0 || x + dx >= width || y + dy >= height) continue;
            cut.join(x, y, way, prices[i * 4 + k]);
          }
        }
      }
      final next = cut.solve();
      var changes = 0;
      var left = 0;
      for (var i = 0; i < count; i++) {
        if (next[i] != isIn[i]) changes++;
        left += next[i];
      }
      if (left < insides * .08) return null;
      isIn = next;
      if (changes < count / 1000) break;
    }
    return _tidied(isIn);
  }

  static const _most = 100.0;
  static const _never = 1 << 24;

  /// What it costs to part each pixel from the four that come after it: less
  /// the more their colours differ.
  Int32List _prices() {
    var sum = 0.0;
    var pairs = 0;
    void each(void Function(int i, int k, double difference, double far) tell) {
      for (var y = 0, i = 0; y < height; y++) {
        for (var x = 0; x < width; x++, i++) {
          for (final (k, way) in const [4, 5, 6, 7].indexed) {
            final (dx, dy) = GridCut.ways[way];
            if (x + dx < 0 || x + dx >= width || y + dy >= height) continue;
            final j = i + dy * width + dx;
            final r = colors[i * 3] - colors[j * 3];
            final g = colors[i * 3 + 1] - colors[j * 3 + 1];
            final b = colors[i * 3 + 2] - colors[j * 3 + 2];
            tell(i, k, r * r + g * g + b * b, dx != 0 && dy != 0 ? 1.4142 : 1);
          }
        }
      }
    }

    each((_, _, difference, _) {
      sum += difference;
      pairs++;
    });
    final usual = math.max(1e-6, 2 * sum / math.max(1, pairs));
    final prices = Int32List(width * height * 4);
    each((i, k, difference, far) {
      prices[i * 4 + k] = (_hold * math.exp(-difference / usual) / far * _fine)
          .round();
    });
    return prices;
  }

  /// Without specks, and without small holes.
  static const _speck = .08;
  static const _hole = .02;

  Uint8List _tidied(Uint8List isIn) {
    final things = _pieces(isIn, 1);
    if (things.isEmpty) return isIn;
    final largest = things.map((piece) => piece.length).reduce(math.max);
    final out = Uint8List.fromList(isIn);
    for (final piece in things) {
      if (piece.length >= largest * _speck) continue;
      for (final i in piece) {
        out[i] = 0;
      }
    }
    for (final piece in _pieces(out, 0)) {
      if (piece.length >= largest * _hole) continue;
      for (final i in piece) {
        out[i] = 1;
      }
    }
    return out;
  }

  /// The pixels that are [value], by what hangs together.
  List<List<int>> _pieces(Uint8List isIn, int value) {
    final pieces = <List<int>>[];
    final isSeen = Uint8List(isIn.length);
    for (var start = 0; start < isIn.length; start++) {
      if (isIn[start] != value || isSeen[start] == 1) continue;
      final piece = [start];
      isSeen[start] = 1;
      void add(int i) {
        if (isIn[i] != value || isSeen[i] == 1) return;
        isSeen[i] = 1;
        piece.add(i);
      }

      for (var next = 0; next < piece.length; next++) {
        final i = piece[next];
        final x = i % width;
        if (x > 0) add(i - 1);
        if (x < width - 1) add(i + 1);
        if (i >= width) add(i - width);
        if (i < isIn.length - width) add(i + width);
      }
      pieces.add(piece);
    }
    return pieces;
  }

  /// [isIn] on the whole photo again, with smooth edges.
  Uint8List enlarged(Uint8List isIn, Pixels photo) {
    final soft = Float32List(isIn.length);
    // Each pixel with those around it, near ones for more.
    const weights = [1, 4, 6, 4, 1];
    final across = Float32List(isIn.length);
    for (var y = 0, i = 0; y < height; y++) {
      for (var x = 0; x < width; x++, i++) {
        var sum = 0;
        for (var k = -2; k <= 2; k++) {
          sum += weights[k + 2] * isIn[y * width + (x + k).clamp(0, width - 1)];
        }
        across[i] = sum / 16;
      }
    }
    for (var y = 0, i = 0; y < height; y++) {
      for (var x = 0; x < width; x++, i++) {
        var sum = 0.0;
        for (var k = -2; k <= 2; k++) {
          sum +=
              weights[k + 2] * across[(y + k).clamp(0, height - 1) * width + x];
        }
        soft[i] = sum / 16;
      }
    }
    final parts = Uint8List(photo.width * photo.height);
    for (var y = box.top; y < box.bottom; y++) {
      final v = ((y - box.top + .5) * height / box.height - .5).clamp(
        0.0,
        height - 1.0,
      );
      final row = math.min(v.floor(), math.max(0, height - 2));
      final low = math.min(row + 1, height - 1);
      for (var x = box.left; x < box.right; x++) {
        final u = ((x - box.left + .5) * width / box.width - .5).clamp(
          0.0,
          width - 1.0,
        );
        final column = math.min(u.floor(), math.max(0, width - 2));
        final next = math.min(column + 1, width - 1);
        final top =
            soft[row * width + column] * (1 - u + column) +
            soft[row * width + next] * (u - column);
        final bottom =
            soft[low * width + column] * (1 - u + column) +
            soft[low * width + next] * (u - column);
        final value = top * (1 - v + row) + bottom * (v - row);
        final t = ((value - .3) / .4).clamp(0.0, 1.0);
        parts[y * photo.width + x] = (t * t * (3 - 2 * t) * 255).round();
      }
    }
    return parts;
  }
}

/// The colours of one side: a few, each with how much it varies and which way.
class _Shades {
  _Shades._(this._each);

  static const _most = 5;

  /// Learns the colours of the pixels that are [value] in [isIn].
  factory _Shades.of(Float32List colors, Uint8List isIn, int value) {
    // Every pixel would tell no more than a few thousand do.
    final all = [
      for (var i = 0; i < isIn.length; i++)
        if (isIn[i] == value) i,
    ];
    final step = math.max(1, all.length ~/ 6000);
    final some = [for (var k = 0; k < all.length; k += step) all[k]];
    double light(int i) =>
        colors[i * 3] * .3 + colors[i * 3 + 1] * .59 + colors[i * 3 + 2] * .11;
    final sorted = [...some]..sort((a, b) => light(a).compareTo(light(b)));
    final count = math.min(_most, some.length);
    // They start evenly from dark to light, so the same photo always gives the
    // same.
    final centers = [
      for (var k = 0; k < count; k++)
        [
          for (var part = 0; part < 3; part++)
            colors[sorted[((k + .5) * sorted.length / count).floor()] * 3 +
                part],
        ],
    ];
    final groups = Uint8List(some.length);
    for (var round = 0; round < 6; round++) {
      final sums = List.generate(count, (_) => Float64List(4));
      for (var n = 0; n < some.length; n++) {
        final i = some[n];
        var best = 0;
        var least = double.infinity;
        for (var k = 0; k < count; k++) {
          final r = colors[i * 3] - centers[k][0];
          final g = colors[i * 3 + 1] - centers[k][1];
          final b = colors[i * 3 + 2] - centers[k][2];
          final distance = r * r + g * g + b * b;
          if (distance < least) (best, least) = (k, distance);
        }
        groups[n] = best;
        final sum = sums[best];
        sum[0] += colors[i * 3];
        sum[1] += colors[i * 3 + 1];
        sum[2] += colors[i * 3 + 2];
        sum[3]++;
      }
      for (var k = 0; k < count; k++) {
        if (sums[k][3] == 0) continue;
        for (var part = 0; part < 3; part++) {
          centers[k][part] = sums[k][part] / sums[k][3];
        }
      }
    }
    return _Shades._([
      for (var k = 0; k < count; k++)
        ?_Shade.of(
          colors,
          [
            for (var n = 0; n < some.length; n++)
              if (groups[n] == k) some[n],
          ],
          centers[k],
          some.length,
        ),
    ]);
  }

  final List<_Shade> _each;

  /// How little the colour of pixel [i] is like any of these.
  double strangenessOf(Float32List colors, int i) {
    var least = double.infinity;
    for (final shade in _each) {
      least = math.min(least, shade.strangenessOf(colors, i));
    }
    return least;
  }
}

class _Shade {
  _Shade._(this._center, this._inverse, this._base);

  static _Shade? of(
    Float32List colors,
    List<int> pixels,
    List<double> center,
    int all,
  ) {
    if (pixels.length < 4) return null;
    // How the parts vary together: rr, rg, rb, gg, gb, bb.
    var rr = 0.0, rg = 0.0, rb = 0.0, gg = 0.0, gb = 0.0, bb = 0.0;
    for (final i in pixels) {
      final r = colors[i * 3] - center[0];
      final g = colors[i * 3 + 1] - center[1];
      final b = colors[i * 3 + 2] - center[2];
      rr += r * r;
      rg += r * g;
      rb += r * b;
      gg += g * g;
      gb += g * b;
      bb += b * b;
    }
    final n = pixels.length;
    // A flat ground still has some grain that is not seen here.
    const grain = 9.0;
    rr = rr / n + grain;
    gg = gg / n + grain;
    bb = bb / n + grain;
    rg /= n;
    rb /= n;
    gb /= n;
    final a = gg * bb - gb * gb;
    final b = rb * gb - rg * bb;
    final c = rg * gb - rb * gg;
    final size = rr * a + rg * b + rb * c;
    if (size <= 0) return null;
    return _Shade._(center, [
      a / size,
      b / size,
      c / size,
      (rr * bb - rb * rb) / size,
      (rb * rg - rr * gb) / size,
      (rr * gg - rg * rg) / size,
    ], math.log(size) / 2 - math.log(n / all));
  }

  final List<double> _center;

  /// The inverse of how the parts vary together.
  final List<double> _inverse;
  final double _base;

  double strangenessOf(Float32List colors, int i) {
    final r = colors[i * 3] - _center[0];
    final g = colors[i * 3 + 1] - _center[1];
    final b = colors[i * 3 + 2] - _center[2];
    final [rr, rg, rb, gg, gb, bb] = _inverse;
    return _base +
        (r * r * rr +
                g * g * gg +
                b * b * bb +
                2 * (r * g * rg + r * b * rb + g * b * gb)) /
            2;
  }
}
