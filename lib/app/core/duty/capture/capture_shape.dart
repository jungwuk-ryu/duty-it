import 'dart:math' as math;
import 'dart:typed_data';

/// How much of the ink is on a pixel, 0 to 1.
typedef InkAt = double Function(int x, int y);

/// What a mark or a word looks like whatever its size and colour: how dark it
/// is at [width] by [height] places, made comparable, and how wide it is for
/// its height.
class CaptureShape {
  const CaptureShape(this.values, this.aspect);

  /// Measures what [ink] shows between the edges. The same letter lies on the
  /// pixels a little differently each time it is drawn, and a photo blurs it,
  /// so its edges are taken to be where half of the ink is. [ink] is asked
  /// beyond the edges, too.
  factory CaptureShape.of(InkAt ink, int left, int top, int right, int bottom) {
    double column(int x) {
      var most = 0.0;
      for (var y = top; y < bottom; y++) {
        most = math.max(most, ink(x, y));
      }
      return most;
    }

    double row(int y) {
      var most = 0.0;
      for (var x = left; x < right; x++) {
        most = math.max(most, ink(x, y));
      }
      return most;
    }

    final x0 = _edge(column, left, right);
    final x1 =
        left + right - _edge((x) => column(left + right - 1 - x), left, right);
    final y0 = _edge(row, top, bottom);
    final y1 =
        top + bottom - _edge((y) => row(top + bottom - 1 - y), top, bottom);
    final w = math.max(1.0, x1 - x0);
    final h = math.max(1.0, y1 - y0);
    final size = math.max(w / width, h / height);
    final values = Float32List(length);
    for (var j = 0; j < height; j++) {
      final up = (y0 + y1) / 2 + (j - height / 2) * size;
      final from = math.max(up, y0);
      final to = math.min(up + size, y1);
      if (from >= to) continue;
      for (var i = 0; i < width; i++) {
        final side = (x0 + x1) / 2 + (i - width / 2) * size;
        values[j * width + i] =
            _sumOf(
              ink,
              math.max(side, x0),
              from,
              math.min(side + size, x1),
              to,
            ) /
            (size * size);
      }
    }
    return CaptureShape(_softened(values), w / h);
  }

  /// Where [ink] first reaches a half on the way from [from] to [to].
  static double _edge(double Function(int at) ink, int from, int to) {
    var before = ink(from - 1);
    for (var at = from; at < to; at++) {
      final own = ink(at);
      if (own < .5) {
        before = own;
        continue;
      }
      // Between the middles of the two pixels.
      return before >= .5
          ? from - .5
          : at - .5 + (.5 - before) / (own - before);
    }
    return from.toDouble();
  }

  /// All the ink between edges that may lie within pixels.
  static double _sumOf(
    InkAt ink,
    double left,
    double top,
    double right,
    double bottom,
  ) {
    if (left >= right) return 0;
    var sum = 0.0;
    for (var y = top.floor(); y < bottom; y++) {
      final high = math.min(bottom, y + 1) - math.max(top, y);
      for (var x = left.floor(); x < right; x++) {
        sum += ink(x, y) * (math.min(right, x + 1) - math.max(left, x)) * high;
      }
    }
    return sum;
  }

  /// What most of [shapes] have in common.
  factory CaptureShape.mean(List<CaptureShape> shapes) {
    final sum = Float32List(length);
    for (final shape in shapes) {
      for (var i = 0; i < length; i++) {
        sum[i] += shape.values[i];
      }
    }
    return CaptureShape(
      normalized(sum),
      medianOf([for (final shape in shapes) shape.aspect]),
    );
  }

  /// The same in letters that are only [share] as wide.
  CaptureShape narrowed(double share) {
    final paper = values.reduce(math.min);
    // How much of the height a place is, before and after.
    double sizeOf(double aspect) => math.max(aspect / width, 1 / height);
    final own = sizeOf(aspect);
    final its = sizeOf(aspect * share);
    double at(int x, int y) => x < 0 || y < 0 || x >= width || y >= height
        ? paper
        : values[y * width + x];

    final out = Float32List(length);
    for (var j = 0; j < height; j++) {
      final y = (j + .5 - height / 2) * its / own + height / 2 - .5;
      final top = y.floor();
      final v = y - top;
      for (var i = 0; i < width; i++) {
        final x = (i + .5 - width / 2) * its / share / own + width / 2 - .5;
        final left = x.floor();
        final u = x - left;
        out[j * width + i] =
            (at(left, top) * (1 - u) + at(left + 1, top) * u) * (1 - v) +
            (at(left, top + 1) * (1 - u) + at(left + 1, top + 1) * u) * v;
      }
    }
    return CaptureShape(normalized(out), aspect * share);
  }

  static const width = 44;
  static const height = 20;
  static const length = width * height;

  final Float32List values;
  final double aspect;

  /// 1 for the same shape, about 0 for two that have nothing in common. Moves
  /// one over the other a little, as edges are never cut quite alike.
  double likeness(CaptureShape other) {
    final a = values;
    final b = other.values;
    var most = -1.0;
    for (var dy = -1; dy < 2; dy++) {
      for (var dx = -2; dx < 3; dx++) {
        var sum = 0.0;
        final bottom = math.min(height, height - dy);
        final right = math.min(width, width - dx);
        for (var y = math.max(0, -dy); y < bottom; y++) {
          final row = y * width;
          final otherRow = (y + dy) * width + dx;
          for (var x = math.max(0, -dx); x < right; x++) {
            sum += a[row + x] * b[otherRow + x];
          }
        }
        if (sum > most) most = sum;
      }
    }
    return most;
  }

  /// How well this fits the word [other], whose width for its height is known.
  double fits(CaptureShape other) =>
      likeness(other) - .3 * math.log(aspect / other.aspect).abs();

  static Float32List _softened(Float32List values) {
    final soft = Float32List(length);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        var sum = 0.0;
        for (var j = -1; j < 2; j++) {
          for (var i = -1; i < 2; i++) {
            final u = x + i;
            final w = y + j;
            if (u < 0 || w < 0 || u >= width || w >= height) continue;
            sum += values[w * width + u] * (i == 0 ? 2 : 1) * (j == 0 ? 2 : 1);
          }
        }
        soft[y * width + x] = sum / 16;
      }
    }
    return normalized(soft);
  }
}

/// [ink] between the edges made [columns] by [rows], each place the mean of
/// what lies under it.
Float32List shrink(
  InkAt ink,
  int left,
  int top,
  int right,
  int bottom,
  int columns,
  int rows,
) {
  final out = Float32List(columns * rows);
  final w = right - left;
  final h = bottom - top;
  for (var j = 0; j < rows; j++) {
    final y0 = top + h * j / rows;
    final y1 = top + h * (j + 1) / rows;
    for (var i = 0; i < columns; i++) {
      final x0 = left + w * i / columns;
      final x1 = left + w * (i + 1) / columns;
      var sum = 0.0;
      var area = 0.0;
      for (var y = y0.floor(); y < y1; y++) {
        final high = math.min(y1, y + 1) - math.max(y0, y);
        if (high <= 0) continue;
        for (var x = x0.floor(); x < x1; x++) {
          final wide = math.min(x1, x + 1) - math.max(x0, x);
          if (wide <= 0) continue;
          sum += ink(x, y) * wide * high;
          area += wide * high;
        }
      }
      out[j * columns + i] = area > 0 ? sum / area : 0;
    }
  }
  return out;
}

/// [values] moved and scaled so that the product of two says how alike they
/// are, whatever the contrast was.
Float32List normalized(Float32List values) {
  var mean = 0.0;
  for (final value in values) {
    mean += value;
  }
  mean /= values.length;
  final out = Float32List(values.length);
  var sum = 0.0;
  for (var i = 0; i < values.length; i++) {
    out[i] = values[i] - mean;
    sum += out[i] * out[i];
  }
  final size = math.sqrt(sum);
  if (size == 0) return out;
  for (var i = 0; i < out.length; i++) {
    out[i] /= size;
  }
  return out;
}

double productOf(Float32List a, Float32List b) {
  var sum = 0.0;
  for (var i = 0; i < a.length; i++) {
    sum += a[i] * b[i];
  }
  return sum;
}

/// The middle one of [values], the upper of two. 0 of none.
double medianOf(List<double> values) {
  if (values.isEmpty) return 0;
  final sorted = [...values]..sort();
  return sorted[sorted.length >> 1];
}

/// [items] from the least [key] up. Those with the same stay as they were,
/// which `List.sort` does not promise.
List<T> sortedBy<T>(Iterable<T> items, num Function(T item) key) {
  final keyed = [
    for (final (index, item) in items.indexed) (key(item), index, item),
  ];
  keyed.sort((a, b) {
    final byKey = a.$1.compareTo(b.$1);
    return byKey != 0 ? byKey : a.$2.compareTo(b.$2);
  });
  return [for (final (_, _, item) in keyed) item];
}
