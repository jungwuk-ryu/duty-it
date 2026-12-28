import 'dart:math' as math;
import 'dart:typed_data';

/// A colour as it is measured: parts from 0 to 255, averages of many too.
class CaptureColor {
  const CaptureColor(this.red, this.green, this.blue);

  static const white = CaptureColor(255, 255, 255);

  final double red;
  final double green;
  final double blue;

  /// How far apart two colours look, about 0 to 765.
  double distanceTo(CaptureColor other) {
    final mean = (red + other.red) / 2;
    final r = red - other.red;
    final g = green - other.green;
    final b = blue - other.blue;
    return math.sqrt(
      (2 + mean / 256) * r * r + 4 * g * g + (2 + (255 - mean) / 256) * b * b,
    );
  }
}

/// A part of a picture, from its left top corner up to its right bottom one.
class CaptureBox {
  const CaptureBox(this.left, this.top, this.right, this.bottom);

  final int left;
  final int top;
  final int right;
  final int bottom;

  int get width => right - left;
  int get height => bottom - top;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
}

/// A picture as the reader takes it: red, green, blue and opacity of each
/// pixel, a byte each, on a ground that is not see-through.
class CaptureImage {
  CaptureImage(this.bytes, {required this.width, required this.height})
    : assert(bytes.length == width * height * 4);

  /// Makes a picture of any size [columns] wide. [premultiplied] are its pixels
  /// as they come from the screen; what is see-through turns white.
  factory CaptureImage.fit(
    Uint8List premultiplied, {
    required int width,
    required int height,
    int columns = captureWidth,
  }) {
    final rows = math.max(1, (height * columns / width).round());
    final (across, acrossFrom) = _weights(width, columns);
    final (down, downFrom) = _weights(height, rows);

    // Across first, only the three parts that are seen.
    final narrow = Float32List(columns * height * 3);
    for (var y = 0, out = 0; y < height; y++) {
      for (var x = 0; x < columns; x++, out += 3) {
        final weights = across[x];
        var at = (y * width + acrossFrom[x]) * 4;
        var r = 0.0, g = 0.0, b = 0.0;
        for (var i = 0; i < weights.length; i++, at += 4) {
          final weight = weights[i];
          final white = 255 - premultiplied[at + 3];
          r += (premultiplied[at] + white) * weight;
          g += (premultiplied[at + 1] + white) * weight;
          b += (premultiplied[at + 2] + white) * weight;
        }
        narrow[out] = r;
        narrow[out + 1] = g;
        narrow[out + 2] = b;
      }
    }
    final bytes = Uint8List(columns * rows * 4);
    final line = columns * 3;
    for (var y = 0, out = 0; y < rows; y++) {
      final weights = down[y];
      final from = downFrom[y] * line;
      for (var x = 0; x < line; x += 3, out += 4) {
        var at = from + x;
        var r = 0.0, g = 0.0, b = 0.0;
        for (var i = 0; i < weights.length; i++, at += line) {
          final weight = weights[i];
          r += narrow[at] * weight;
          g += narrow[at + 1] * weight;
          b += narrow[at + 2] * weight;
        }
        bytes[out] = r.round().clamp(0, 255);
        bytes[out + 1] = g.round().clamp(0, 255);
        bytes[out + 2] = b.round().clamp(0, 255);
        bytes[out + 3] = 255;
      }
    }
    return CaptureImage(bytes, width: columns, height: rows);
  }

  /// How much each of the [from] pixels in a line counts for each of the [to]
  /// it becomes, and which is the first that does.
  static (List<Float32List>, Int32List) _weights(int from, int to) {
    final scale = from / to;
    final reach = math.max(1.0, scale);
    final firsts = Int32List(to);
    final all = <Float32List>[];
    for (var i = 0; i < to; i++) {
      final center = (i + .5) * scale - .5;
      final first = math.max(0, (center - reach).ceil());
      final last = math.min(from - 1, (center + reach).floor());
      final weights = Float32List(last - first + 1);
      var sum = 0.0;
      for (var at = first; at <= last; at++) {
        final weight = math.max(0.0, 1 - (at - center).abs() / reach);
        weights[at - first] = weight;
        sum += weight;
      }
      for (var j = 0; j < weights.length; j++) {
        weights[j] /= sum;
      }
      firsts[i] = first;
      all.add(weights);
    }
    return (all, firsts);
  }

  /// How wide a capture is made before it is read. What the reader measures
  /// against is set for this.
  static const captureWidth = 900;

  /// A month cannot be on a picture lower than this, and one much taller than
  /// a phone is no capture of a month.
  static const leastHeight = 200;
  static const mostHeight = 4200;

  final Uint8List bytes;
  final int width;
  final int height;

  /// Nothing but what is in [box].
  CaptureImage cut(CaptureBox box) {
    final out = Uint8List(box.width * box.height * 4);
    final line = box.width * 4;
    for (var y = 0; y < box.height; y++) {
      final from = ((box.top + y) * width + box.left) * 4;
      out.setRange(y * line, (y + 1) * line, bytes, from);
    }
    return CaptureImage(out, width: box.width, height: box.height);
  }

  /// The picture turned to the right by [quarters] of a whole turn.
  CaptureImage turned(int quarters) {
    if (quarters % 4 == 0) return this;
    final from = Uint32List.sublistView(bytes);
    final to = Uint32List(from.length);
    final (wide, high) = quarters.isOdd ? (height, width) : (width, height);
    for (var y = 0, at = 0; y < high; y++) {
      for (var x = 0; x < wide; x++, at++) {
        final (u, v) = switch (quarters % 4) {
          1 => (y, height - 1 - x),
          2 => (width - 1 - x, height - 1 - y),
          _ => (width - 1 - y, x),
        };
        to[at] = from[v * width + u];
      }
    }
    return CaptureImage(Uint8List.sublistView(to), width: wide, height: high);
  }

  /// How much the pixel at byte [at] stands out from [ground]: the furthest of
  /// its three parts.
  double contrastAt(int at, CaptureColor ground) {
    final r = (bytes[at] - ground.red).abs();
    final g = (bytes[at + 1] - ground.green).abs();
    final b = (bytes[at + 2] - ground.blue).abs();
    return math.max(r, math.max(g, b));
  }

  double contrast(int x, int y, CaptureColor ground) =>
      contrastAt((y * width + x) * 4, ground);

  /// Puts the colour at a place between the pixels into [out], from byte [at]
  /// on. White beyond the edges.
  void sample(double x, double y, Uint8List out, int at) {
    final left = (x - .5).floor();
    final top = (y - .5).floor();
    if (left < 0 || top < 0 || left + 1 >= width || top + 1 >= height) {
      out.fillRange(at, at + 4, 255);
      return;
    }
    final u = x - .5 - left;
    final v = y - .5 - top;
    final first = (top * width + left) * 4;
    final below = first + width * 4;
    for (var part = 0; part < 3; part++) {
      final high = bytes[first + part] * (1 - u) + bytes[first + 4 + part] * u;
      final low = bytes[below + part] * (1 - u) + bytes[below + 4 + part] * u;
      out[at + part] = (high * (1 - v) + low * v).round();
    }
    out[at + 3] = 255;
  }

  /// The colour most of [box] has, and how much of it that is. Looks at every
  /// [step]th pixel.
  ({CaptureColor color, double share}) commonColor(
    CaptureBox box, {
    int step = 1,
  }) {
    final buckets = <int, Float64List>{};
    var total = 0;
    for (var y = box.top; y < box.bottom; y += step) {
      for (var x = box.left; x < box.right; x += step) {
        final at = (y * width + x) * 4;
        final bucket = buckets[_shade(at)] ??= Float64List(4);
        bucket[0]++;
        bucket[1] += bytes[at];
        bucket[2] += bytes[at + 1];
        bucket[3] += bytes[at + 2];
        total++;
      }
    }
    Float64List? most;
    for (final bucket in buckets.values) {
      if (most == null || bucket[0] > most[0]) most = bucket;
    }
    if (most == null) return (color: CaptureColor.white, share: 0);
    final n = most[0];
    return (
      color: CaptureColor(most[1] / n, most[2] / n, most[3] / n),
      share: n / total,
    );
  }

  /// One of 4096 coarse shades the pixel at byte [at] falls into.
  int _shade(int at) =>
      bytes[at] >> 4 << 8 | bytes[at + 1] >> 4 << 4 | bytes[at + 2] >> 4;

  int shadeAt(int at) => _shade(at);
}
