import 'dart:math' as math;
import 'dart:ui';

/// Colors by how they look (OKLCH): one can be made lighter or darker while
/// its hue stays what it is.
abstract final class PerceivedColor {
  /// How well one can be read on the other, from 1 to 21.
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
  }

  /// [ink], made only as much darker or lighter as it takes to be read [on] a
  /// ground with a [contrast] of so much.
  static Color legible(Color ink, {required Color on, required double least}) {
    if (contrast(ink, on) >= least) return ink;
    final (lightness, chroma, hue) = toLch(ink);
    final goesDarker = on.computeLuminance() > .18;
    // From the ink itself to what can always be read.
    var failing = lightness;
    var reading = goesDarker ? 0.0 : 1.0;
    for (var i = 0; i < 20; i++) {
      final middle = (failing + reading) / 2;
      if (contrast(fromLch(middle, chroma, hue), on) >= least) {
        reading = middle;
      } else {
        failing = middle;
      }
    }
    return fromLch(reading, chroma, hue);
  }

  static double _linear(double v) =>
      v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
  static double _gamma(double v) => v <= .0031308
      ? v * 12.92
      : 1.055 * math.pow(v, 1 / 2.4).toDouble() - .055;

  /// The lightness from 0 to 1, the chroma, and the hue in radians.
  static (double, double, double) toLch(Color color) {
    final r = _linear(color.r);
    final g = _linear(color.g);
    final b = _linear(color.b);
    double root(double v) => math.pow(math.max(0, v), 1 / 3).toDouble();
    final l = root(.4122214708 * r + .5363325363 * g + .0514459929 * b);
    final m = root(.2119034982 * r + .6806995451 * g + .1073969566 * b);
    final s = root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    final a = 1.9779984951 * l - 2.4285922050 * m + .4505937099 * s;
    final bb = .0259040371 * l + .7827717662 * m - .8086757660 * s;
    return (
      .2104542553 * l + .7936177850 * m - .0040720468 * s,
      math.sqrt(a * a + bb * bb),
      math.atan2(bb, a),
    );
  }

  static Color fromLch(double lightness, double chroma, double hue) {
    final a = chroma * math.cos(hue);
    final b = chroma * math.sin(hue);
    double cube(double v) => v * v * v;
    final l = cube(lightness + .3963377774 * a + .2158037573 * b);
    final m = cube(lightness - .1055613458 * a - .0638541728 * b);
    final s = cube(lightness - .0894841775 * a - 1.2914855480 * b);
    double channel(double v) => _gamma(v.clamp(0.0, 1.0)).clamp(0.0, 1.0);
    return Color.from(
      alpha: 1,
      red: channel(4.0767416621 * l - 3.3077115913 * m + .2309699292 * s),
      green: channel(-1.2684380046 * l + 2.6097574011 * m - .3413193965 * s),
      blue: channel(-.0041960863 * l - .7034186147 * m + 1.7076147010 * s),
    );
  }
}
