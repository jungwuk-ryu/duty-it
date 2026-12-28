import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/pixels.dart';

/// Makes something flat look like the items of the app: blown up like a
/// cushion, and lit from where their light comes from.
///
/// The shape is a skin held at its edge with air behind it, so what is thin
/// stays thin and what is wide gets plump. All of it is measured for a square
/// of 272 pixels, and scaled for others.
abstract final class SoftLook {
  static const _measured = 272;

  /// [cut] is a thing in the middle of a square, whose side is a multiple of
  /// eight.
  static Pixels of(Pixels cut) {
    final side = cut.width;
    assert(side == cut.height && side % _coarsest == 0);
    final count = side * side;
    final scale = side / _measured;

    final shape = Float32List(count);
    for (var i = 0; i < count; i++) {
      shape[i] = cut.bytes[i * 4 + 3] / 255;
    }
    final depth = _depths(shape, side);
    final rim = _rimOf(cut, depth, scale);

    // Points are rounded off, and all of it grows a little.
    _blur(shape, side, math.max(1, (4 * scale).round()));
    for (var i = 0; i < count; i++) {
      final t = ((shape[i] - .30) / .12).clamp(0.0, 1.0);
      shape[i] = t * t * (3 - 2 * t);
    }

    final colors = _carriedOut(cut, shape, depth, rim, scale);
    final height = _blownUp(shape, side);
    _blur(height, side, math.max(1, (2 * scale).round()));
    return _lit(colors, shape, height, side);
  }

  // ---------- The colours ----------

  /// How deep the edge is that is left out: the seam to what was behind, or
  /// the whole outline of a drawing.
  static double _rimOf(Pixels cut, Float32List depth, double scale) {
    double lightBetween(double from, double to) {
      var sum = 0.0;
      var count = 0;
      for (var i = 0; i < depth.length; i++) {
        if (depth[i] <= from * scale || depth[i] > to * scale) continue;
        sum +=
            cut.bytes[i * 4] * .3 +
            cut.bytes[i * 4 + 1] * .59 +
            cut.bytes[i * 4 + 2] * .11;
        count++;
      }
      return count == 0 ? 0 : sum / count;
    }

    final isOutlined = lightBetween(2, 6) < lightBetween(10, 17) * .62;
    return isOutlined ? 9.5 : 2.5;
  }

  /// The colours of the thing without its rim, carried on outwards to where it
  /// has grown: red, green, blue and how much of a colour there is.
  static Float32List _carriedOut(
    Pixels cut,
    Float32List shape,
    Float32List depth,
    double rim,
    double scale,
  ) {
    final side = cut.width;
    final colors = Float32List(shape.length * 4);
    final wanting = <int>[];
    void put(int i, double room) {
      final alpha = cut.bytes[i * 4 + 3] / 255 * room;
      for (var part = 0; part < 3; part++) {
        colors[i * 4 + part] += cut.bytes[i * 4 + part] * alpha;
      }
      colors[i * 4 + 3] += alpha;
    }

    for (var i = 0; i < shape.length; i++) {
      if (depth[i] > rim * scale) put(i, 1);
      if (shape[i] > 0 && colors[i * 4 + 3] < 1) wanting.add(i);
    }
    void carry(List<double> steps) {
      for (final step in steps) {
        _carry(colors, wanting, side, step * scale);
      }
    }

    carry(rim > 5 ? const [1.5, 1.5, 3, 3, 5] : const [1.5, 3, 4]);
    // What is all rim, like a whisker, has only its own colours.
    for (final i in wanting) {
      put(i, 1 - colors[i * 4 + 3]);
    }
    carry(const [1.5, 3, 5]);
    return colors;
  }

  static const _ways = 12;

  /// Fills each pixel of [wanting] up with the colours [step] away from it.
  static void _carry(
    Float32List colors,
    List<int> wanting,
    int side,
    double step,
  ) {
    final before = Float32List.fromList(colors);
    for (final i in wanting) {
      final room = 1 - before[i * 4 + 3];
      if (room < .004) continue;
      final x = i % side;
      final y = i ~/ side;
      var r = 0.0, g = 0.0, b = 0.0, a = 0.0;
      var left = 1.0;
      for (var way = 0; way < _ways; way++) {
        final u = x + step * math.cos(way * 2 * math.pi / _ways);
        final v = y + step * math.sin(way * 2 * math.pi / _ways);
        final column = u.floor();
        final row = v.floor();
        if (column < 0 || row < 0 || column + 1 >= side || row + 1 >= side) {
          continue;
        }
        final toRight = u - column;
        final toBottom = v - row;
        final at = (row * side + column) * 4;
        final below = at + side * 4;
        double part(int part) =>
            (before[at + part] * (1 - toRight) +
                    before[at + 4 + part] * toRight) *
                (1 - toBottom) +
            (before[below + part] * (1 - toRight) +
                    before[below + 4 + part] * toRight) *
                toBottom;
        final alpha = part(3);
        if (alpha <= 0) continue;
        r += part(0);
        g += part(1);
        b += part(2);
        a += alpha;
        left *= 1 - math.min(1, alpha);
      }
      if (a <= 0) continue;
      final share = room * (1 - left) / a;
      colors[i * 4] += r * share;
      colors[i * 4 + 1] += g * share;
      colors[i * 4 + 2] += b * share;
      colors[i * 4 + 3] += a * share;
    }
  }

  // ---------- The shape ----------

  /// How far each pixel is from the edge of the thing it is in, after
  /// Felzenszwalb and Huttenlocher.
  static Float32List _depths(Float32List shape, int side) {
    const far = 1e9;
    final depths = Float32List(shape.length);
    for (var i = 0; i < shape.length; i++) {
      depths[i] = shape[i] > .5 ? far : 0;
    }
    final line = Float64List(side);
    final lowest = Int32List(side);
    final meets = Float64List(side + 1);
    for (final (step, next) in [(side, 1), (1, side)]) {
      for (var j = 0; j < side; j++) {
        final start = j * next;
        for (var i = 0; i < side; i++) {
          line[i] = depths[start + i * step];
        }
        var k = 0;
        lowest[0] = 0;
        meets[0] = -far;
        meets[1] = far;
        for (var q = 1; q < side; q++) {
          double meeting() {
            final p = lowest[k];
            return (line[q] + q * q - line[p] - p * p) / (2 * q - 2 * p);
          }

          var at = meeting();
          while (at <= meets[k] && k > 0) {
            k--;
            at = meeting();
          }
          if (at <= meets[k]) at = meets[k];
          k++;
          lowest[k] = q;
          meets[k] = at;
          meets[k + 1] = far;
        }
        k = 0;
        for (var q = 0; q < side; q++) {
          while (meets[k + 1] < q) {
            k++;
          }
          final p = lowest[k];
          depths[start + q * step] = (q - p) * (q - p) + line[p];
        }
      }
    }
    for (var i = 0; i < depths.length; i++) {
      depths[i] = math.sqrt(depths[i]);
    }
    return depths;
  }

  static const _coarsest = 8;

  /// How high the skin stands: none at the edge, and smooth like soap inside.
  /// Coarse steps first, which the finer ones start from.
  static Float32List _blownUp(Float32List shape, int side) {
    var skin = Float32List(0);
    var columns = 0;
    for (final (cell, rounds, eager) in const [
      (_coarsest, 90, 1.82),
      (4, 60, 1.9),
      (2, 44, 1.9),
    ]) {
      final n = side ~/ cell;
      final isIn = Uint8List(n * n);
      final next = Float32List(n * n);
      for (var y = 0; y < n; y++) {
        for (var x = 0; x < n; x++) {
          var sum = 0.0;
          for (var v = y * cell; v < (y + 1) * cell; v++) {
            for (var u = x * cell; u < (x + 1) * cell; u++) {
              sum += shape[v * side + u];
            }
          }
          if (sum <= cell * cell * .5) continue;
          isIn[y * n + x] = 1;
          if (columns > 0) {
            next[y * n + x] = skin[(y >> 1) * columns + (x >> 1)];
          }
        }
      }
      final push = cell * cell / 4;
      for (var round = 0; round < rounds; round++) {
        for (var turn = 0; turn < 2; turn++) {
          for (var y = 1; y < n - 1; y++) {
            for (var x = 1 + (y + turn & 1); x < n - 1; x += 2) {
              final i = y * n + x;
              if (isIn[i] == 0) continue;
              final around =
                  next[i - 1] + next[i + 1] + next[i - n] + next[i + n];
              next[i] += eager * (around / 4 + push - next[i]);
            }
          }
        }
      }
      skin = next;
      columns = n;
    }
    final height = Float32List(shape.length);
    for (var y = 0; y < side; y++) {
      final v = ((y - .5) / 2).clamp(0.0, columns - 1.001);
      final row = v.floor();
      final toBottom = v - row;
      for (var x = 0; x < side; x++) {
        final u = ((x - .5) / 2).clamp(0.0, columns - 1.001);
        final column = u.floor();
        final toRight = u - column;
        final at = row * columns + column;
        final high = skin[at] * (1 - toRight) + skin[at + 1] * toRight;
        final low =
            skin[at + columns] * (1 - toRight) +
            skin[at + columns + 1] * toRight;
        height[y * side + x] = math.sqrt(
          2 * math.max(0, high * (1 - toBottom) + low * toBottom),
        );
      }
    }
    return height;
  }

  /// Three means along each line, both ways, are as good as a real blur.
  static void _blur(Float32List values, int side, int reach) {
    final other = Float32List(values.length);
    final width = 2 * reach + 1;
    for (var round = 0; round < 3; round++) {
      for (final (from, to, step, next) in [
        (values, other, 1, side),
        (other, values, side, 1),
      ]) {
        for (var j = 0; j < side; j++) {
          final start = j * next;
          var sum = 0.0;
          for (var i = -reach; i <= reach; i++) {
            sum += from[start + i.clamp(0, side - 1) * step];
          }
          for (var i = 0; i < side; i++) {
            to[start + i * step] = sum / width;
            sum +=
                from[start + math.min(side - 1, i + reach + 1) * step] -
                from[start + math.max(0, i - reach) * step];
          }
        }
      }
    }
  }

  // ---------- The light ----------

  /// A soft light from the top left, more of it on what faces up, a shine, and
  /// a glow along the edge.
  static Pixels _lit(
    Float32List colors,
    Float32List shape,
    Float32List height,
    int side,
  ) {
    final (lightX, lightY, lightZ) = (-.42, -.62, .66);
    final (shineX, shineY, shineZ) = (-.24, -.40, .885);
    const warmth = [1.03, 1.0, .985];
    const glow = [.20, .16, .18];
    final out = Pixels.empty(side, side);
    final parts = Float64List(3);
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        final i = y * side + x;
        final amount = colors[i * 4 + 3];
        if (shape[i] <= 0 || amount <= 0) continue;
        final slopeX =
            (height[x < side - 1 ? i + 1 : i] - height[x > 0 ? i - 1 : i]) / 2;
        final slopeY =
            (height[y < side - 1 ? i + side : i] -
                height[y > 0 ? i - side : i]) /
            2;
        final z = 1 / math.sqrt(slopeX * slopeX + slopeY * slopeY + 1);
        final (normalX, normalY) = (-slopeX * z, -slopeY * z);
        final facing = math.max(
          0,
          normalX * lightX + normalY * lightY + z * lightZ,
        );
        final upwards = .5 - .5 * normalY;
        final shine = math.max(
          0.0,
          normalX * shineX + normalY * shineY + z * shineZ,
        );
        final edge = (1 - z) * (1 - z) * (.35 + .65 * upwards);
        final light = .66 + .15 * upwards + .34 * facing;
        final spot = .30 * math.pow(shine, 46) + .13 * math.pow(shine, 7);
        for (var part = 0; part < 3; part++) {
          parts[part] = colors[i * 4 + part] / amount / 255;
        }
        final grey = parts[0] * .3 + parts[1] * .59 + parts[2] * .11;
        // Shade makes colours richer, not greyer.
        final rich = 1.08 + math.max(0, 1 - light) * .55;
        for (var part = 0; part < 3; part++) {
          var value = math.max(0.0, grey + (parts[part] - grey) * rich);
          value *= light * warmth[part];
          value += (1 - value) * spot;
          value += (1 - value) * edge * glow[part];
          out.bytes[i * 4 + part] = (value * 255).round().clamp(0, 255);
        }
        out.bytes[i * 4 + 3] = (shape[i] * 255).round();
      }
    }
    return out;
  }
}
