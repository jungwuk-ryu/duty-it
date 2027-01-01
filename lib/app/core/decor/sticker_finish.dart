import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/distances.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';

/// What is left around a sticker where it is cut out.
enum StickerEdge {
  none('없음', null),
  white('흰색', 0xFFFFFF),
  pink('분홍', 0xFFBFD3),
  yellow('노랑', 0xFFE07A),
  mint('민트', 0xAFEBCF),
  sky('하늘', 0xB0D8FF),
  violet('보라', 0xD3C4FF),
  black('검정', 0x23262D);

  const StickerEdge(this.label, this.color);

  final String label;

  /// Red, green and blue.
  final int? color;
}

/// What a sticker is printed on.
enum StickerShine {
  none('기본'),
  gloss('유광'),
  hologram('홀로그램'),
  glitter('반짝이');

  const StickerShine(this.label);

  final String label;
}

/// How a sticker is finished, whatever it looks like.
class StickerFinish {
  const StickerFinish({
    this.edge = StickerEdge.none,
    this.shine = StickerShine.none,
  });

  final StickerEdge edge;
  final StickerShine shine;

  bool get isPlain => edge == StickerEdge.none && shine == StickerShine.none;

  StickerFinish copyWith({StickerEdge? edge, StickerShine? shine}) =>
      StickerFinish(edge: edge ?? this.edge, shine: shine ?? this.shine);

  @override
  bool operator ==(Object other) =>
      other is StickerFinish && other.edge == edge && other.shine == shine;

  @override
  int get hashCode => Object.hash(edge, shine);

  /// All widths are measured for a picture of this size.
  static const _measured = 272;

  /// [picture] as a sticker that is finished like this. One that [isDrawn] with
  /// large pixels gets no others.
  Pixels of(Pixels picture, {bool isDrawn = false}) => isPlain
      ? picture
      : _Press(
          this,
          picture,
          isDrawn: isDrawn,
          scale: isDrawn
              ? .2
              : math.max(picture.width, picture.height) / _measured,
        ).pressed();
}

class _Press {
  _Press(
    this.finish,
    Pixels picture, {
    required this.isDrawn,
    required this.scale,
  }) : border = finish.edge == StickerEdge.none
           ? 0
           : isDrawn
           ? 2
           : 12 * scale {
    // The cut is found from both sides of its line.
    final room = border == 0 ? 0 : (border + _bays * scale + 5).ceil();
    art = room == 0
        ? picture
        : picture.cut(
            PixelBox(-room, -room, picture.width + room, picture.height + room),
          );
  }

  /// Bays narrower than twice this are not cut out.
  static const _bays = 9;

  final StickerFinish finish;

  /// The picture with room for what goes around it.
  late final Pixels art;
  final bool isDrawn;
  final double scale;
  final double border;

  int get width => art.width;
  int get height => art.height;

  Pixels pressed() {
    final count = width * height;
    final shape = _cut();
    final colors = _printed(shape);
    final into = distancesTo(
      (i) => shape[i] < .5,
      width: width,
      height: height,
    );
    switch (finish.shine) {
      case StickerShine.none:
        break;
      case StickerShine.gloss:
        _bevel(colors, into, 1);
        _gloss(colors);
      case StickerShine.hologram:
        _hologram(colors);
        _bevel(colors, into, .8);
        _stars(colors, into, count: 4, largest: 15);
      case StickerShine.glitter:
        _glitter(colors);
        _bevel(colors, into, .5);
        _stars(colors, into, count: 9, largest: 20);
    }
    final shadow = border == 0 ? null : _shadowOf(shape);
    final out = Pixels.empty(width, height);
    for (var i = 0; i < count; i++) {
      final part = shape[i];
      final under = (shadow?[i] ?? 0) * (1 - part);
      final all = part + under;
      if (all < .004) continue;
      for (var k = 0; k < 3; k++) {
        final color = colors[i * 3 + k].clamp(0.0, 1.0);
        final shade = _shadowColor[k] / 255;
        out.bytes[i * 4 + k] = ((color * part + shade * under) / all * 255)
            .round();
      }
      out.bytes[i * 4 + 3] = (all * 255).round();
    }
    return out;
  }

  // ---------- The shape ----------

  /// How much of each pixel is the sticker: the thing with its border, whose
  /// line is smoother than that of the thing.
  Float32List _cut() {
    final count = width * height;
    final shape = Float32List(count);
    for (var i = 0; i < count; i++) {
      shape[i] = art.bytes[i * 4 + 3] / 255;
    }
    if (border == 0) return shape;
    final away = distancesTo(
      (i) => shape[i] > .5,
      width: width,
      height: height,
    );
    if (isDrawn) {
      for (var i = 0; i < count; i++) {
        shape[i] = away[i] < border + .4 ? 1 : 0;
      }
      return shape;
    }
    // Grown by more than that and shrunk again, it has no narrow bays.
    final extra = _bays * scale;
    final back = distancesTo(
      (i) => away[i] > border + extra,
      width: width,
      height: height,
    );
    for (var i = 0; i < count; i++) {
      shape[i] = math.max(
        shape[i],
        // At the edge of the picture there is nothing to shrink from.
        math.min(
          (border + .5 - away[i] + extra).clamp(0.0, 1.0),
          (back[i] - extra + .5).clamp(0.0, 1.0),
        ),
      );
    }
    return shape;
  }

  /// The thing printed on what it is cut from, from 0 to 1 for each of red,
  /// green and blue.
  Float32List _printed(Float32List shape) {
    final color = finish.edge.color;
    final paper = color == null
        ? null
        : [(color >> 16) / 255, (color >> 8 & 255) / 255, (color & 255) / 255];
    final rim = paper == null || isDrawn
        ? null
        : distancesTo((i) => shape[i] < .5, width: width, height: height);
    final colors = Float32List(shape.length * 3);
    for (var i = 0; i < shape.length; i++) {
      if (shape[i] == 0) continue;
      final part = paper == null ? 1.0 : art.bytes[i * 4 + 3] / 255;
      // White paper on a white day ends somewhere.
      final ends = rim == null
          ? 1.0
          : .9 + .1 * (rim[i] / (1.8 * scale)).clamp(0.0, 1.0);
      for (var k = 0; k < 3; k++) {
        colors[i * 3 + k] =
            art.bytes[i * 4 + k] / 255 * part +
            (paper == null ? 0 : paper[k] * ends * (1 - part));
      }
    }
    return colors;
  }

  static const _shadowColor = [34, 38, 84];

  Float32List _shadowOf(Float32List shape) {
    final shadow = Float32List(shape.length);
    if (isDrawn) {
      // One pixel to the right and down.
      for (var y = 1; y < height; y++) {
        for (var x = 1; x < width; x++) {
          if (shape[(y - 1) * width + x - 1] > .5) {
            shadow[y * width + x] = .26;
          }
        }
      }
      return shadow;
    }
    final away = distancesTo(
      (i) => shape[i] > .5,
      width: width,
      height: height,
    );
    final down = (1.6 * scale).round();
    final wide = 2.4 * scale;
    for (var y = down; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final far = away[(y - down) * width + x] / wide;
        shadow[y * width + x] = .3 * math.exp(-far * far);
      }
    }
    return shadow;
  }

  // ---------- The light on it ----------

  void _each(void Function(int i, double u, double v) tell) {
    final size = math.max(width, height);
    final left = (size - width) / 2, top = (size - height) / 2;
    for (var y = 0, i = 0; y < height; y++) {
      for (var x = 0; x < width; x++, i++) {
        if (art.bytes[i * 4 + 3] == 0 && border == 0) continue;
        tell(i, (x + left) / size, (y + top) / size);
      }
    }
  }

  void _lighten(Float32List colors, int i, double by) {
    for (var k = 0; k < 3; k++) {
      final at = i * 3 + k;
      colors[at] += by > 0 ? (1 - colors[at]) * by : colors[at] * by;
    }
  }

  /// A thick clear coat, which catches the light at the top left of its edge
  /// and has a shade at the bottom right.
  void _bevel(Float32List colors, Float32List into, double strength) {
    if (isDrawn) return;
    final wide = 6 * scale;
    for (var y = 1; y < height - 1; y++) {
      for (var x = 1; x < width - 1; x++) {
        final i = y * width + x;
        if (into[i] <= 0 || into[i] > wide) continue;
        final slopeX = into[i + 1] - into[i - 1];
        final slopeY = into[i + width] - into[i - width];
        final steep = math.sqrt(slopeX * slopeX + slopeY * slopeY);
        if (steep < .2) continue;
        final facing = (slopeX * .55 + slopeY * .83) / steep;
        final near = 1 - into[i] / wide;
        final amount = near * near * strength;
        _lighten(
          colors,
          i,
          facing > 0 ? .75 * facing * amount : .3 * facing * amount,
        );
      }
    }
  }

  /// The light of a window on a clear coat: it ends in a curve, with a thin
  /// streak behind it.
  void _gloss(Float32List colors) {
    final soft = isDrawn ? .001 : .008;
    double band(double at, double from, double to) =>
        ((at - from) / soft).clamp(0.0, 1.0) *
        ((to - at) / soft).clamp(0.0, 1.0);
    _each((i, u, v) {
      final at = u * .62 + v + .34 * (u - .35) * (u - .35);
      final light =
          band(at, -1, .66) * (.16 + .26 * (at / .66).clamp(0.0, 1.0)) +
          band(at, .71, .755) * .30;
      _lighten(colors, i, light);
    });
  }

  /// How much of what shows at [i] is the paper, which shines more than what
  /// is printed on it.
  double _paperAt(int i) => border == 0 ? 0 : 1 - art.bytes[i * 4 + 3] / 255;

  /// The colours of the rainbow, in which it breaks the light.
  void _hologram(Float32List colors) {
    _each((i, u, v) {
      var at =
          u * 1.5 +
          v * 1.1 +
          .10 * math.sin(7 * u + 3 * v) +
          .07 * math.sin(11 * v - 5 * u);
      if (isDrawn) at = (at * 14).floor() / 14;
      double wave(double of) => .5 + .5 * math.cos(2 * math.pi * of);
      final paper = _paperAt(i);
      final tint = .17 + .15 * paper, glow = .18;
      final streak = math.pow(wave(at * 1.5 + .2), 8) * .30;
      for (var k = 0; k < 3; k++) {
        final hue = wave(at * 1.25 + k / 3);
        final own = colors[i * 3 + k];
        // It tints what is light, and glows on what is dark.
        colors[i * 3 + k] =
            own * (1 - tint * (1 - hue)) + (1 - own) * glow * (.25 + .75 * hue);
      }
      _lighten(colors, i, streak);
    });
  }

  static double _random(int a, int b, int c) {
    var hash = a * 374761393 + b * 668265263 + c * 2147483647;
    hash = (hash ^ hash >> 13) * 1274126177 & 0x7fffffff;
    return (hash ^ hash >> 16 & 0xffff) % 10007 / 10007;
  }

  /// Flakes, each of which mirrors a little more or less of the light.
  void _glitter(Float32List colors) {
    final flake = isDrawn ? 1.0 : 4.6 * scale;
    for (var y = 0, i = 0; y < height; y++) {
      for (var x = 0; x < width; x++, i++) {
        final column = (x / flake).floor(), row = (y / flake).floor();
        var (bestX, bestY) = (column, row);
        if (!isDrawn) {
          var least = double.infinity;
          for (var b = row - 1; b <= row + 1; b++) {
            for (var a = column - 1; a <= column + 1; a++) {
              final dx = (a + _random(a, b, 1)) * flake - x;
              final dy = (b + _random(a, b, 2)) * flake - y;
              final far = dx * dx + dy * dy;
              if (far < least) (least, bestX, bestY) = (far, a, b);
            }
          }
        }
        final light = _random(bestX, bestY, 3);
        // Few steps, so that it takes little room.
        final amount = light > .965
            ? .85
            : light > .90
            ? .45
            : light > .72
            ? .13
            : light > .25
            ? 0.0
            // On white paper only what is darker can be told apart.
            : -.03 - .09 * _paperAt(i);
        if (amount != 0) _lighten(colors, i, amount);
      }
    }
  }

  /// Stars where the light comes back at once.
  void _stars(
    Float32List colors,
    Float32List into, {
    required int count,
    required double largest,
  }) {
    final placed = <(int, int)>[];
    final size = math.max(width, height);
    for (var turn = 0; turn < 400 && placed.length < count; turn++) {
      final x = (_random(turn, 7, 11) * width).floor();
      final y = (_random(turn, 13, 17) * height).floor();
      if (into[y * width + x] < 5 * scale) continue;
      final isNear = placed.any((other) {
        final dx = other.$1 - x, dy = other.$2 - y;
        return dx * dx + dy * dy < size * size * .045;
      });
      if (isNear) continue;
      placed.add((x, y));
      final reach = isDrawn
          ? 2.0 + placed.length % 2
          : largest * scale * (.55 + .45 * _random(turn, 19, 23));
      for (var v = y - reach.ceil(); v <= y + reach.ceil(); v++) {
        for (var u = x - reach.ceil(); u <= x + reach.ceil(); u++) {
          if (u < 0 || v < 0 || u >= width || v >= height) continue;
          final a = (u - x).abs() / reach, b = (v - y).abs() / reach;
          final inside = 1 - math.sqrt(a) - math.sqrt(b);
          final glow = math.max(0.0, 1 - (a * a + b * b) * 2.2) * .35;
          final light = isDrawn
              ? (a == 0 || b == 0) && a + b < 1
                    ? 1 - .5 * (a + b)
                    : 0.0
              : math.max(glow, (inside * reach * .5).clamp(0.0, 1.0));
          if (light > 0) _lighten(colors, v * width + u, light);
        }
      }
    }
  }
}
