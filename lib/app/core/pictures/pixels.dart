import 'dart:math' as math;
import 'dart:typed_data';

/// A picture as plain bytes: red, green, blue and opacity of each pixel. What
/// is see-through does not darken the colours.
class Pixels {
  Pixels(this.bytes, {required this.width, required this.height})
    : assert(bytes.length == width * height * 4);

  Pixels.empty(this.width, this.height) : bytes = Uint8List(width * height * 4);

  final Uint8List bytes;
  final int width;
  final int height;

  /// Nothing but what is in [box], which may reach beyond the edges.
  Pixels cut(PixelBox box) {
    final out = Pixels.empty(box.width, box.height);
    final left = math.max(0, box.left);
    final right = math.min(width, box.right);
    if (left >= right) return out;
    for (var y = math.max(0, box.top); y < math.min(height, box.bottom); y++) {
      final at = ((y - box.top) * box.width + left - box.left) * 4;
      out.bytes.setRange(
        at,
        at + (right - left) * 4,
        bytes,
        (y * width + left) * 4,
      );
    }
    return out;
  }

  /// Leaves only as much of each colour as can be seen, as a screen wants it.
  void mixIn() {
    for (var at = 0; at < bytes.length; at += 4) {
      final part = bytes[at + 3];
      if (part == 255) continue;
      for (var i = at; i < at + 3; i++) {
        bytes[i] = bytes[i] * part ~/ 255;
      }
    }
  }

  /// The least box around all that can be seen well.
  PixelBox? get bounds =>
      PixelBox.around(width, height, (at) => bytes[at * 4 + 3] > 24);
}

/// A part of a picture, from its left top corner up to its right bottom one.
class PixelBox {
  const PixelBox(this.left, this.top, this.right, this.bottom);

  /// Around every pixel [holds] says yes to; null where there is none.
  static PixelBox? around(int width, int height, bool Function(int at) holds) {
    var left = width, top = height, right = 0, bottom = 0;
    for (var y = 0, at = 0; y < height; y++) {
      for (var x = 0; x < width; x++, at++) {
        if (!holds(at)) continue;
        if (x < left) left = x;
        if (x >= right) right = x + 1;
        if (y < top) top = y;
        bottom = y + 1;
      }
    }
    return right == 0 ? null : PixelBox(left, top, right, bottom);
  }

  final int left;
  final int top;
  final int right;
  final int bottom;

  int get width => right - left;
  int get height => bottom - top;
}
