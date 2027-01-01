import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/pixels.dart';

/// Draws something again with a few large pixels, as by hand: clear colours,
/// small things such as eyes kept, light from the top left and a dark line
/// around.
abstract final class PixelLook {
  /// How many pixels there are, across and down, with the line around.
  static const cells = 48;

  /// How large the thing should be for each of them.
  static const cell = 8;

  static const _colors = 16;

  /// [cut] is a thing in the middle of a square, [cells] times [cell] wide,
  /// with no less than one cell free around it.
  static Pixels of(Pixels cut) {
    final side = cut.width ~/ cell;
    final colors = _cellsOf(cut, side);
    _clear(colors);
    final palette = _paletteOf([for (final color in colors) ?color]);
    final drawn = List<int?>.generate(colors.length, (i) {
      final color = colors[i];
      return color == null ? null : _nearest(palette, color);
    });
    _tidy(drawn, palette, side);
    _light(drawn, palette, side);
    return _outlined(drawn, palette, side);
  }

  /// One colour for each cell, or none where the thing is not.
  static List<_Lab?> _cellsOf(Pixels cut, int side) {
    final wide = cut.width;
    final [alpha, light, greenRed, blueYellow] = _brought(cut);
    final cells = List<_Lab?>.filled(side * side, null);
    for (var j = 0; j < side; j++) {
      for (var i = 0; i < side; i++) {
        final places = [
          for (var v = 0; v < cell; v++)
            for (var u = 0; u < cell; u++) (j * cell + v) * wide + i * cell + u,
        ];
        _Lab meanOf(double Function(int at) weigh) {
          var all = 0.0, l = 0.0, a = 0.0, b = 0.0;
          for (final at in places) {
            if (alpha[at] == 0) continue;
            final weight = weigh(at);
            all += weight;
            l += light[at] * weight;
            a += greenRed[at] * weight;
            b += blueYellow[at] * weight;
          }
          return _Lab(l / all, a / all, b / all);
        }

        final covered = places.fold(0.0, (sum, at) => sum + alpha[at]);
        if (covered < places.length * .45) continue;
        final mean = meanOf((at) => alpha[at]);
        // What stands out of its cell counts for more, or a mean would leave
        // nothing of an eye. After Weber and others, "Rapid, Detail-Preserving
        // Image Downscaling".
        cells[j * side + i] = meanOf(
          (at) =>
              alpha[at] *
              (.02 + mean.to(_Lab(light[at], greenRed[at], blueYellow[at]))),
        );
      }
    }
    return cells;
  }

  /// How much of the thing each pixel is, and its colour, with all that is
  /// fine brought out: it has to be seen with far fewer of them.
  static List<Float32List> _brought(Pixels cut) {
    final count = cut.width * cut.height;
    final alpha = Float32List(count);
    final planes = [for (var k = 0; k < 3; k++) Float32List(count)];
    final lights = <double>[];
    for (var i = 0; i < count; i++) {
      final part = cut.bytes[i * 4 + 3];
      if (part == 0) continue;
      alpha[i] = part / 255;
      final color = _Lab.ofRgb(
        cut.bytes[i * 4],
        cut.bytes[i * 4 + 1],
        cut.bytes[i * 4 + 2],
      );
      planes[0][i] = color.l;
      planes[1][i] = color.a;
      planes[2][i] = color.b;
      if (i % 7 == 0) lights.add(color.l);
    }
    if (lights.isNotEmpty) {
      // Something dark is drawn lighter than it is, so that there is more to
      // see of it than its outline.
      lights.sort();
      final middle = lights[lights.length ~/ 2].clamp(.05, .95);
      final bend = (math.log(.56) / math.log(middle)).clamp(.62, 1.0);
      for (var i = 0; i < count; i++) {
        if (alpha[i] > 0) planes[0][i] = math.pow(planes[0][i], bend) * 1.0;
      }
    }
    for (final (k, plane) in planes.indexed) {
      final near = _blurred(plane, alpha, cut.width, cell * 5 ~/ 8);
      final far = _blurred(plane, alpha, cut.width, cell * 5 ~/ 2);
      final (fine, coarse) = k == 0 ? (1.2, .45) : (.8, 0.0);
      for (var i = 0; i < count; i++) {
        if (alpha[i] == 0) continue;
        plane[i] += fine * (plane[i] - near[i]) + coarse * (near[i] - far[i]);
      }
    }
    return [alpha, ...planes];
  }

  /// The mean of what is no more than [reach] away, across and down.
  static Float32List _blurred(
    Float32List plane,
    Float32List alpha,
    int wide,
    int reach,
  ) {
    final high = plane.length ~/ wide;
    var values = Float32List(plane.length);
    var weights = Float32List.fromList(alpha);
    for (var i = 0; i < plane.length; i++) {
      values[i] = plane[i] * alpha[i];
    }
    Float32List slide(Float32List from, {required bool isDown}) {
      final out = Float32List(from.length);
      final (lines, length, step, next) = isDown
          ? (wide, high, wide, 1)
          : (high, wide, 1, wide);
      for (var line = 0; line < lines; line++) {
        final start = line * next;
        var sum = 0.0;
        for (var k = 0; k < math.min(reach, length); k++) {
          sum += from[start + k * step];
        }
        for (var k = 0; k < length; k++) {
          if (k + reach < length) sum += from[start + (k + reach) * step];
          if (k - reach - 1 >= 0) sum -= from[start + (k - reach - 1) * step];
          out[start + k * step] = sum;
        }
      }
      return out;
    }

    for (final isDown in const [false, true]) {
      values = slide(values, isDown: isDown);
      weights = slide(weights, isDown: isDown);
    }
    for (var i = 0; i < values.length; i++) {
      values[i] = weights[i] > .01 ? values[i] / weights[i] : 0;
    }
    return values;
  }

  /// Stretches the colours of a dull photo from dark to light, and makes them
  /// a little stronger.
  static void _clear(List<_Lab?> cells) {
    final lights = [for (final cell in cells) ?cell?.l]..sort();
    if (lights.isEmpty) return;
    final dark = lights[(lights.length * .03).floor()];
    final light = lights[(lights.length * .97).floor()];
    // One of a single colour has nothing to stretch.
    final wide = math.max(.25, light - dark);
    final middle = (dark + light) / 2;
    final target = math.min(.82, math.max(wide, math.min(.74, wide * 1.45)));
    final center = (middle + .04).clamp(.14 + target / 2, .97 - target / 2);
    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];
      if (cell == null) continue;
      final l = (center + (cell.l - middle) / wide * target).clamp(.1, .985);
      cells[i] = _Lab(l, cell.a * 1.18, cell.b * 1.18);
    }
  }

  // ---------- The colours ----------

  /// The few colours that come nearest to all of [colors]. Each starts as the
  /// one that is furthest from those before, so that a small thing of its own
  /// colour keeps that.
  static List<_Lab> _paletteOf(List<_Lab> colors) {
    if (colors.isEmpty) return const [];
    var l = 0.0, a = 0.0, b = 0.0;
    for (final color in colors) {
      l += color.l;
      a += color.a;
      b += color.b;
    }
    final n = colors.length;
    final palette = [_Lab(l / n, a / n, b / n)];
    final away = Float64List(n)..fillRange(0, n, double.infinity);
    while (palette.length < _colors) {
      var furthest = 0;
      for (var i = 0; i < n; i++) {
        away[i] = math.min(away[i], palette.last.to(colors[i]));
        if (away[i] > away[furthest]) furthest = i;
      }
      // Nobody could tell more of them apart.
      if (away[furthest] < .035) break;
      palette.add(colors[furthest]);
    }
    for (var round = 0; round < 8; round++) {
      final sums = List.generate(palette.length, (_) => Float64List(4));
      for (final color in colors) {
        final sum = sums[_nearest(palette, color)];
        sum[0] += color.l;
        sum[1] += color.a;
        sum[2] += color.b;
        sum[3]++;
      }
      for (final (k, sum) in sums.indexed) {
        if (sum[3] == 0) continue;
        palette[k] = _Lab(sum[0] / sum[3], sum[1] / sum[3], sum[2] / sum[3]);
      }
    }
    return palette;
  }

  static int _nearest(List<_Lab> palette, _Lab color) {
    var best = 0;
    var least = double.infinity;
    for (final (k, each) in palette.indexed) {
      final distance = each.to(color);
      if (distance < least) (best, least) = (k, distance);
    }
    return best;
  }

  // ---------- The drawing ----------

  static int? _at(List<int?> drawn, int side, int x, int y) =>
      x < 0 || y < 0 || x >= side || y >= side ? null : drawn[y * side + x];

  /// Takes out single pixels that are hardly different from those around, as
  /// the grain of a photo leaves them.
  static void _tidy(List<int?> drawn, List<_Lab> palette, int side) {
    final before = [...drawn];
    for (var y = 0, i = 0; y < side; y++) {
      for (var x = 0; x < side; x++, i++) {
        final own = before[i];
        if (own == null) continue;
        final counts = <int, int>{};
        for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
          final other = _at(before, side, x + dx, y + dy);
          if (other != null) counts[other] = (counts[other] ?? 0) + 1;
        }
        if (counts.containsKey(own)) continue;
        for (final MapEntry(key: other, value: count) in counts.entries) {
          if (count >= 2 && palette[own].to(palette[other]) < .14) {
            drawn[i] = other;
            break;
          }
        }
      }
    }
  }

  /// Lights the edge at the top left, and shades the one at the bottom right.
  static void _light(List<int?> drawn, List<_Lab> palette, int side) {
    final before = [...drawn];
    final tones = palette.length;
    final lit = [
      for (final color in palette) _Lab(color.l + .07, color.a, color.b),
    ];
    final shaded = [
      for (final color in palette)
        _Lab(color.l * .84, color.a * 1.02, color.b * 1.02 - .008),
    ];
    palette
      ..addAll(lit)
      ..addAll(shaded);
    for (var y = 0, i = 0; y < side; y++) {
      for (var x = 0; x < side; x++, i++) {
        final own = before[i];
        if (own == null) continue;
        bool isOut(int dx, int dy) => _at(before, side, x + dx, y + dy) == null;
        final isLit = isOut(0, -1) || isOut(-1, 0);
        final isShaded = isOut(0, 1) || isOut(1, 0);
        if (isLit == isShaded) continue;
        drawn[i] = own + (isLit ? tones : 2 * tones);
      }
    }
  }

  /// The drawing with a line around it, in a dark tone of what is next to it.
  static Pixels _outlined(List<int?> drawn, List<_Lab> palette, int side) {
    final out = Pixels.empty(side, side);
    for (var y = 0, i = 0; y < side; y++) {
      for (var x = 0; x < side; x++, i++) {
        _Lab color;
        if (drawn[i] case final own?) {
          color = palette[own];
        } else {
          final around = [
            for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)])
              if (_at(drawn, side, x + dx, y + dy) case final own?)
                palette[own],
          ];
          if (around.isEmpty) continue;
          var l = 0.0, a = 0.0, b = 0.0;
          for (final each in around) {
            l += each.l;
            a += each.a;
            b += each.b;
          }
          final n = around.length;
          color = _Lab(
            (l / n * .36).clamp(.16, .34),
            a / n * .8 + .006,
            b / n * .8 - .018,
          );
        }
        final (r, g, b) = color.rgb;
        out.bytes
          ..[i * 4] = r
          ..[i * 4 + 1] = g
          ..[i * 4 + 2] = b
          ..[i * 4 + 3] = 255;
      }
    }
    return out;
  }
}

/// A colour by how light it is and two hues, in which a step looks as large
/// everywhere. After Ottosson, "Oklab".
class _Lab {
  const _Lab(this.l, this.a, this.b);

  factory _Lab.ofRgb(int red, int green, int blue) {
    final r = _linear[red], g = _linear[green], b = _linear[blue];
    final l = _root(.4122214708 * r + .5363325363 * g + .0514459929 * b);
    final m = _root(.2119034982 * r + .6806995451 * g + .1073969566 * b);
    final s = _root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    return _Lab(
      .2104542553 * l + .7936177850 * m - .0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + .4505937099 * s,
      .0259040371 * l + .7827717662 * m - .8086757660 * s,
    );
  }

  static final Float64List _linear = Float64List.fromList([
    for (var i = 0; i < 256; i++)
      i <= 10 ? i / 255 / 12.92 : math.pow((i / 255 + .055) / 1.055, 2.4) * 1.0,
  ]);

  static double _root(double value) => math.pow(value, 1 / 3) * 1.0;

  final double l;
  final double a;
  final double b;

  double to(_Lab other) {
    final x = l - other.l, y = a - other.a, z = b - other.b;
    return math.sqrt(x * x + y * y + z * z);
  }

  (int, int, int) get rgb {
    double cube(double value) => value * value * value;
    final x = cube(l + .3963377774 * a + .2158037573 * b);
    final y = cube(l - .1055613458 * a - .0638541728 * b);
    final z = cube(l - .0894841775 * a - 1.2914855480 * b);
    int part(double value) {
      final clamped = value.clamp(0.0, 1.0);
      final curved = clamped <= .0031308
          ? clamped * 12.92
          : 1.055 * math.pow(clamped, 1 / 2.4) - .055;
      return (curved * 255).round();
    }

    return (
      part(4.0767416621 * x - 3.3077115913 * y + .2309699292 * z),
      part(-1.2684380046 * x + 2.6097574011 * y - .3413193965 * z),
      part(-.0041960863 * x - .7034186147 * y + 1.7076147010 * z),
    );
  }
}
