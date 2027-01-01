import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// A word drawn in one of the phone's fonts, cut to its ink.
class GlyphMask {
  const GlyphMask(this.opacity, {required this.width, required this.height});

  /// Cuts what is drawn between the edges out of [sheet], [stride] pixels wide
  /// with red, green, blue and opacity for each. Null where nothing is.
  static GlyphMask? cut(
    Uint8List sheet, {
    required int stride,
    required int left,
    required int top,
    required int right,
    required int bottom,
  }) {
    var x0 = right, y0 = bottom, x1 = -1, y1 = -1;
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        if (sheet[(y * stride + x) * 4 + 3] <= 90) continue;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
    if (x1 < x0 || y1 < y0) return null;
    final width = x1 - x0 + 1;
    final height = y1 - y0 + 1;
    final opacity = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        opacity[y * width + x] = sheet[((y + y0) * stride + x + x0) * 4 + 3];
      }
    }
    return GlyphMask(opacity, width: width, height: height);
  }

  /// 0 to 255 for each pixel, row by row.
  final Uint8List opacity;
  final int width;
  final int height;

  double at(int x, int y) => x < 0 || y < 0 || x >= width || y >= height
      ? 0
      : opacity[y * width + x] / 255;

  /// The digit 1 standing on a foot, as in handwriting: the stroke of this one
  /// with a line under it.
  GlyphMask onFoot() {
    final foot = math.max(1, (height * .1).round());
    // Where the stroke meets the line, and how far that goes on either side.
    var stroke = 0.0, ink = 0.0;
    for (var x = 0; x < width; x++) {
      stroke += at(x, height - 1) * x;
      ink += at(x, height - 1);
    }
    final middle = ink == 0 ? width / 2 : stroke / ink;
    final reach = (height * .27).round();
    final left = math.min(0, middle.round() - reach);
    final right = math.max(width, middle.round() + reach);
    final wide = right - left;
    final standing = Uint8List(wide * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < wide; x++) {
        final isFoot = y >= height - foot && (x + left - middle).abs() <= reach;
        standing[y * wide + x] = isFoot ? 255 : (at(x + left, y) * 255).round();
      }
    }
    return GlyphMask(standing, width: wide, height: height);
  }
}

/// What digits and the words of a calendar look like in the fonts of this
/// phone, where the capture was most likely made. The reader knows letters by
/// comparing with these, so nothing has to be asked of a server or a service.
class CaptureGlyphs {
  CaptureGlyphs._(this._digits, this._words);

  factory CaptureGlyphs(Map<String, List<GlyphMask>> masks) {
    final digits = <_DigitShape>[];
    final words = <String, List<CaptureShape>>{};
    for (final MapEntry(key: text, value: drawn) in masks.entries) {
      final shapes = words[text] = <CaptureShape>[];
      for (final mask in drawn) {
        if (int.tryParse(text) case final digit? when text.length == 1) {
          digits.add(_DigitShape.of(digit, mask));
          if (digit == 1) digits.add(_DigitShape.of(digit, mask.onFoot()));
        }
        final shape = CaptureShape.of(mask.at, 0, 0, mask.width, mask.height);
        final isKnown = shapes.any(
          (other) =>
              productOf(other.values, shape.values) > .995 &&
              (other.aspect - shape.aspect).abs() < .03,
        );
        if (!isKnown) shapes.add(shape);
      }
    }
    return CaptureGlyphs._(digits, words);
  }

  /// These, and the words in narrow letters as well. Screens with little room
  /// for a day use such.
  CaptureGlyphs get alsoNarrow => CaptureGlyphs._(_digits, {
    for (final MapEntry(key: word, value: shapes) in _words.entries)
      word: [...shapes, for (final shape in shapes) shape.narrowed(_narrow)],
  });

  static const _narrow = .76;

  static const digitWidth = 12;
  static const digitHeight = 18;

  final List<_DigitShape> _digits;
  final Map<String, List<CaptureShape>> _words;

  /// The digit that [shape], [digitWidth] by [digitHeight] and [aspect] wide
  /// for its height, looks most like, and how much.
  ({int value, double score}) digit(Float32List shape, double aspect) {
    final best = List.filled(10, -1.0);
    for (final digit in _digits) {
      final score =
          productOf(shape, digit.values) -
          .32 * math.log(aspect / digit.aspect).abs();
      if (score > best[digit.value]) best[digit.value] = score;
    }
    var value = 0;
    for (var i = 1; i < 10; i++) {
      if (best[i] > best[value]) value = i;
    }
    return (value: value, score: best[value]);
  }

  /// How much two words look alike as they are drawn.
  double likeness(String word, String other) => (_words[word] ?? const [])
      .map((drawn) => wordScore(drawn, other))
      .fold(-1, math.max);

  /// How much [shape] looks like [word]. -1 for a word that was not drawn.
  double wordScore(CaptureShape shape, String word) {
    var best = -1.0;
    for (final drawn in _words[word] ?? const <CaptureShape>[]) {
      final score = shape.fits(drawn);
      if (score > best) best = score;
    }
    return best;
  }
}

class _DigitShape {
  const _DigitShape(this.value, this.values, this.aspect);

  factory _DigitShape.of(int value, GlyphMask mask) => _DigitShape(
    value,
    normalized(
      shrink(
        mask.at,
        0,
        0,
        mask.width,
        mask.height,
        CaptureGlyphs.digitWidth,
        CaptureGlyphs.digitHeight,
      ),
    ),
    mask.width / mask.height,
  );

  final int value;
  final Float32List values;
  final double aspect;
}
