import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/grid_cut.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';

/// What is known of a pixel before the colours are looked at.
abstract final class Known {
  static const out = 0;
  static const nothing = 1;
  static const isIn = 2;
}

/// A part of a photo made small, to tell a thing on it from its ground with
/// nothing but the colours to go by.
///
/// Both sides have a few colours each. A pixel leans to the one it looks like,
/// and the edge runs where the colours change. That gives better colours for
/// both, and so on. After Rother, Kolmogorov and Blake, "GrabCut".
class SmallPhoto {
  SmallPhoto._(this.box, this.width, this.height, this.colors);

  /// Makes [box] of [photo] so small that no side is longer than [side].
  factory SmallPhoto.of(Pixels photo, PixelBox box, int side) {
    final scale = math.min(1.0, side / math.max(box.width, box.height));
    final width = math.max(1, (box.width * scale).round());
    final height = math.max(1, (box.height * scale).round());
    final small = SmallPhoto._(
      box,
      width,
      height,
      Float32List(width * height * 3),
    );
    final colors = small.colors;
    small._eachPart((i, left, top, right, bottom) {
      var r = 0, g = 0, b = 0;
      for (var v = top; v < bottom; v++) {
        for (var u = left; u < right; u++) {
          final at = (v * photo.width + u) * 4;
          r += photo.bytes[at];
          g += photo.bytes[at + 1];
          b += photo.bytes[at + 2];
        }
      }
      final n = (right - left) * (bottom - top);
      colors[i * 3] = r / n;
      colors[i * 3 + 1] = g / n;
      colors[i * 3 + 2] = b / n;
    });
    return small;
  }

  final PixelBox box;
  final int width;
  final int height;

  /// Red, green and blue of each pixel.
  final Float32List colors;

  int get count => width * height;

  /// Tells of each pixel which part of the photo it stands for.
  void _eachPart(
    void Function(int i, int left, int top, int right, int bottom) tell,
  ) {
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
        tell(i, left, top, right, bottom);
      }
    }
  }

  /// 1 for each pixel that is for the most part under [mask].
  Uint8List under(CutMask mask) {
    final isIn = Uint8List(count);
    _eachPart((i, left, top, right, bottom) {
      var part = 0;
      for (var v = top; v < bottom; v++) {
        for (var u = left; u < right; u++) {
          part += mask.parts[v * mask.width + u];
        }
      }
      if (part > 127.5 * (right - left) * (bottom - top)) isIn[i] = 1;
    });
    return isIn;
  }

  /// What parting two neighbours of the same colour costs.
  static const _hold = 50.0;

  /// Prices are whole numbers, this many to one.
  static const _fine = 64;

  static const _most = 100.0;
  static const _never = 1 << 24;

  /// Looks once which pixels are the thing, where [isIn] is what was taken for
  /// it so far and [known] what is not to be asked.
  Uint8List part(Uint8List isIn, Uint8List known) {
    final thing = _Shades.of(colors, isIn, 1);
    final ground = _Shades.of(colors, isIn, 0);
    final cut = GridCut(width, height);
    for (var y = 0, i = 0; y < height; y++) {
      for (var x = 0; x < width; x++, i++) {
        cut.lean(x, y, switch (known[i]) {
          Known.out => -_never,
          Known.isIn => _never,
          _ =>
            ((ground.strangenessOf(colors, i) - thing.strangenessOf(colors, i))
                        .clamp(-_most, _most) *
                    _fine)
                .round(),
        });
        for (final (k, way) in const [4, 5, 6, 7].indexed) {
          final (dx, dy) = GridCut.ways[way];
          if (x + dx < 0 || x + dx >= width || y + dy >= height) continue;
          cut.join(x, y, way, _prices[i * 4 + k]);
        }
      }
    }
    return cut.solve();
  }

  /// What it costs to part each pixel from the four that come after it: less
  /// the more their colours differ.
  late final Int32List _prices = () {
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
    final prices = Int32List(count * 4);
    each((i, k, difference, far) {
      prices[i * 4 + k] = (_hold * math.exp(-difference / usual) / far * _fine)
          .round();
    });
    return prices;
  }();

  /// How clearly the colours change along the edge of [isIn], from 0 to 1, and
  /// how much of the way around the photo it takes up.
  ({double clear, double atRim}) edgeOf(Uint8List isIn) {
    var sum = 0.0;
    var pairs = 0;
    var rim = 0;
    for (var y = 0, i = 0; y < height; y++) {
      for (var x = 0; x < width; x++, i++) {
        if (isIn[i] == 1 &&
            (x == 0 || y == 0 || x == width - 1 || y == height - 1)) {
          rim++;
        }
        // Beside it, and below.
        for (final (k, j) in [
          (0, x < width - 1 ? i + 1 : i),
          (2, y < height - 1 ? i + width : i),
        ]) {
          if (isIn[i] == isIn[j]) continue;
          sum += 1 - _prices[i * 4 + k] / (_hold * _fine);
          pairs++;
        }
      }
    }
    return (
      clear: pairs == 0 ? 0 : sum / pairs,
      atRim: rim / math.max(1, 2 * (width + height) - 4),
    );
  }

  /// Without specks, and without small holes.
  static const _speck = .08;
  static const _hole = .02;

  /// [isIn] without them.
  Uint8List tidied(Uint8List isIn) {
    final things = pieces(isIn, 1);
    if (things.isEmpty) return isIn;
    final largest = things.map((piece) => piece.length).reduce(math.max);
    final out = Uint8List.fromList(isIn);
    for (final piece in things) {
      if (piece.length >= largest * _speck) continue;
      for (final i in piece) {
        out[i] = 0;
      }
    }
    for (final piece in pieces(out, 0)) {
      if (piece.length >= largest * _hole) continue;
      for (final i in piece) {
        out[i] = 1;
      }
    }
    return out;
  }

  /// The pixels that are [value], by what hangs together.
  List<List<int>> pieces(Uint8List isIn, int value) {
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

  // It is asked about every pixel over and over.
  late final double _r = _center[0], _g = _center[1], _b = _center[2];
  late final double _rr = _inverse[0], _rg = _inverse[1], _rb = _inverse[2];
  late final double _gg = _inverse[3], _gb = _inverse[4], _bb = _inverse[5];

  double strangenessOf(Float32List colors, int i) {
    final r = colors[i * 3] - _r;
    final g = colors[i * 3 + 1] - _g;
    final b = colors[i * 3 + 2] - _b;
    return _base +
        (r * r * _rr +
                g * g * _gg +
                b * b * _bb +
                2 * (r * g * _rg + r * b * _rb + g * b * _gb)) /
            2;
  }
}
