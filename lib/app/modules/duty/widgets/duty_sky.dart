import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The sky over the card at one minute of the day: its colors, what hangs in
/// it, and the ink that reads on it.
@immutable
class DutySky {
  const DutySky._({
    required this.colors,
    required this.isLight,
    required this.isSunUp,
    required this.progress,
    required this.stars,
  });

  factory DutySky.at(DateTime now) =>
      DutySky.atMinute(now.hour * 60 + now.minute);

  factory DutySky.atMinute(int minute) {
    var i = 0;
    while (i < _stops.length - 2 && _stops[i + 1].$1 <= minute) {
      i++;
    }
    final (from, before) = _stops[i];
    final (to, after) = _stops[i + 1];
    final t = (minute - from) / (to - from);
    final raw = [
      for (var c = 0; c < 3; c++) Color.lerp(before[c], after[c], t)!,
    ];
    final isLight =
        (raw[0].computeLuminance() + raw[1].computeLuminance()) / 2 > .3;
    final isSunUp = minute >= _sunrise && minute <= _sunset;
    return DutySky._(
      colors: [for (final color in raw) _legible(color, isLight)],
      isLight: isLight,
      isSunUp: isSunUp,
      progress: isSunUp
          ? (minute - _sunrise) / (_sunset - _sunrise)
          : ((minute - _sunset + 1440) % 1440) / (1440 - _sunset + _sunrise),
      stars: isSunUp ? 0 : (minute > 1100 || minute < 400 ? 1 : .45),
    );
  }

  static const _sunrise = 463;
  static const _sunset = 1040;

  static const _stops = <(int, List<Color>)>[
    (0, [Color(0xFF060916), Color(0xFF0C1438), Color(0xFF182158)]),
    (330, [Color(0xFF070B22), Color(0xFF121B4C), Color(0xFF28306A)]),
    (410, [Color(0xFF131A4A), Color(0xFF3A3B7C), Color(0xFF8A5F84)]),
    (463, [Color(0xFF283C86), Color(0xFF6B6FA8), Color(0xFFE0997E)]),
    (540, [Color(0xFF5C9AE2), Color(0xFF9BC3F1), Color(0xFFDDECFF)]),
    (720, [Color(0xFF4D93E5), Color(0xFF8BBCF2), Color(0xFFD3E8FF)]),
    (900, [Color(0xFF689FE4), Color(0xFFA6C8F0), Color(0xFFF2DCC0)]),
    (1000, [Color(0xFF6E8DD3), Color(0xFFBDB2D6), Color(0xFFF6C49A)]),
    (1040, [Color(0xFF3D4B92), Color(0xFFB27A8F), Color(0xFFEFA37C)]),
    (1080, [Color(0xFF1B2460), Color(0xFF463E80), Color(0xFF94688A)]),
    (1140, [Color(0xFF0B133E), Color(0xFF19225F), Color(0xFF2C3275)]),
    (1440, [Color(0xFF060916), Color(0xFF0C1438), Color(0xFF182158)]),
  ];

  /// From the top down.
  final List<Color> colors;

  /// Bright enough for dark letters.
  final bool isLight;
  final bool isSunUp;

  /// How far the sun or the moon is on its way across, from 0 to 1.
  final double progress;

  /// How much of the stars shows.
  final double stars;

  static const _darkInk = Color(0xFF0F1A33);
  static const _whiteInk = Color(0xFFFFFFFF);

  /// Letters, and what they sit on when turned around as on a button.
  Color get ink => isLight ? _darkInk : _whiteInk;
  Color get inverse => isLight ? _whiteInk : _darkInk;

  Color get chip => isLight ? const Color(0x94FFFFFF) : const Color(0x29FFFFFF);
  Color get track =>
      isLight ? const Color(0x1F0F1A33) : const Color(0x2EFFFFFF);
  Color get sleep =>
      isLight ? const Color(0x6B283478) : const Color(0x75B0B8FF);
  Color get nap => isLight ? const Color(0x80545CEC) : const Color(0x8CBEC4FF);

  /// Something written down.
  Color get done => isLight ? const Color(0xFF0C7A5F) : const Color(0xFF7CF0CE);

  static const contrast = 4.6;

  static double contrastBetween(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
  }

  static bool _reads(Color sky, bool isLight) {
    Color over(Color ink, double alpha) =>
        Color.alphaBlend(ink.withValues(alpha: alpha), sky);
    if (isLight) return contrastBetween(over(_darkInk, .84), sky) >= contrast;
    return contrastBetween(_whiteInk, over(_whiteInk, .16)) >= contrast &&
        contrastBetween(over(_whiteInk, .84), sky) >= contrast;
  }

  /// Dusk and dawn put a pale band under white letters: a color is made only
  /// as much darker, or lighter under dark letters, as they need to read.
  static Color _legible(Color sky, bool isLight) {
    if (_reads(sky, isLight)) return sky;
    final (l, c, h) = _toOklch(sky);
    // Darker colors take on more chroma, so that a peach glow turns to deep
    // amber and not to brown.
    Color at(double lightness) => _fromOklch(
      lightness,
      isLight ? c : c * (1 + 1.2 * (l - lightness) / math.max(l, .01)),
      h,
    );
    var low = isLight ? l : 0.0;
    var high = isLight ? 1.0 : l;
    for (var i = 0; i < 20; i++) {
      final middle = (low + high) / 2;
      if (_reads(at(middle), isLight) == isLight) {
        high = middle;
      } else {
        low = middle;
      }
    }
    return at(isLight ? high : low);
  }

  static double _linear(double v) =>
      v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
  static double _gamma(double v) => v <= .0031308
      ? v * 12.92
      : 1.055 * math.pow(v, 1 / 2.4).toDouble() - .055;

  static (double, double, double) _toOklch(Color color) {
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

  static Color _fromOklch(double lightness, double chroma, double hue) {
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

  @override
  bool operator ==(Object other) =>
      other is DutySky &&
      other.progress == progress &&
      other.isSunUp == isSunUp &&
      other.colors[0] == colors[0] &&
      other.colors[1] == colors[1] &&
      other.colors[2] == colors[2];

  @override
  int get hashCode => Object.hash(progress, isSunUp, colors[0], colors[2]);
}

/// Paints a [DutySky]. Folded to one line, its sun or moon comes down to stand
/// at the left like an icon.
class DutySkyPainter extends CustomPainter {
  const DutySkyPainter({required this.sky, this.fold = 0});

  final DutySky sky;

  /// 0 for the whole card, 1 for one line of it.
  final double fold;

  static const _stars = <(double, double, double)>[
    (.58, .07, 1.2),
    (.66, .21, 1),
    (.74, .41, 1.4),
    (.63, .36, 1),
    (.86, .33, 1.1),
    (.93, .48, 1),
    (.79, .09, 1.3),
    (.97, .16, 1),
    (.51, .16, 1),
    (.90, .62, 1.2),
  ];
  static const _foldedStars = <(double, double, double)>[
    (.47, .13, 1.2),
    (.55, .30, 1),
    (.60, .82, 1.3),
    (.51, .60, 1),
    (.31, .09, 1),
    (.96, .22, 1.1),
    (.19, .88, 1),
    (.70, .91, 1.2),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: sky.colors,
          stops: const [0, .6, 1],
        ).createShader(bounds),
    );
    if (sky.stars > 0) {
      final star = Paint();
      void draw(List<(double, double, double)> stars, double opacity) {
        if (opacity <= 0) return;
        star.color = Colors.white.withValues(alpha: sky.stars * opacity);
        for (final (x, y, radius) in stars) {
          canvas.drawCircle(
            Offset(x * size.width, y * size.height),
            radius,
            star,
          );
        }
      }

      draw(_stars, 1 - fold);
      draw(_foldedStars, fold);
    }
    _paintOrb(canvas, size);
  }

  /// Clear of the words: up and to the right, where the title does not reach.
  void _paintOrb(Canvas canvas, Size size) {
    double lerp(double a, double b) => a + (b - a) * fold;
    final open = Offset(
      size.width * (.84 + sky.progress * .12),
      6 - math.sin(math.pi * sky.progress) * 14,
    );
    final center = Offset(lerp(open.dx, 35), lerp(open.dy, size.height / 2));
    final radius = lerp(sky.isSunUp ? 48 : 36, 18);
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final glow = radius * (sky.isSunUp ? 1.9 : 1.75);
    canvas.drawCircle(
      center,
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: sky.isSunUp
              ? const [Color(0x7DFFBE5A), Color(0x00FFBE5A)]
              : const [Color(0x54CDD2FF), Color(0x00CDD2FF)],
          stops: const [.42, 1],
        ).createShader(Rect.fromCircle(center: center, radius: glow)),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: sky.isSunUp
              ? const Alignment(-.28, -.36)
              : const Alignment(-.32, -.4),
          radius: .82,
          colors: sky.isSunUp
              ? const [
                  Color(0xFFFFFBEA),
                  Color(0xFFFFE7A3),
                  Color(0xFFFFC75C),
                  Color(0xFFF59A36),
                ]
              : const [Color(0xFFFFFFFF), Color(0xFFEEEBFA), Color(0xFFC2BFDD)],
          stops: sky.isSunUp ? const [0, .22, .55, 1] : const [0, .38, 1],
        ).createShader(bounds),
    );
    if (!sky.isSunUp) {
      final crater = Paint()..color = const Color(0x478C8CB4);
      canvas
        ..drawCircle(
          center + Offset(radius * .28, radius * .2),
          radius * .16,
          crater,
        )
        ..drawCircle(
          center + Offset(-radius * .2, radius * .42),
          radius * .11,
          crater,
        );
    }
  }

  @override
  bool shouldRepaint(DutySkyPainter oldDelegate) =>
      sky != oldDelegate.sky || fold != oldDelegate.fold;
}
