import 'dart:math' as math;
import 'dart:typed_data';

/// How far each pixel of a picture is from the nearest one that is [isThere],
/// after Felzenszwalb and Huttenlocher.
Float32List distancesTo(
  bool Function(int at) isThere, {
  required int width,
  required int height,
}) {
  const far = 1e9;
  final distances = Float32List(width * height);
  for (var i = 0; i < distances.length; i++) {
    distances[i] = isThere(i) ? 0 : far;
  }
  final longest = math.max(width, height);
  final line = Float64List(longest);
  final lowest = Int32List(longest);
  final meets = Float64List(longest + 1);
  for (final (lines, length, step, next) in [
    (width, height, width, 1),
    (height, width, 1, width),
  ]) {
    for (var j = 0; j < lines; j++) {
      final start = j * next;
      for (var i = 0; i < length; i++) {
        line[i] = distances[start + i * step];
      }
      var k = 0;
      lowest[0] = 0;
      meets[0] = -far;
      meets[1] = far;
      for (var q = 1; q < length; q++) {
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
      for (var q = 0; q < length; q++) {
        while (meets[k + 1] < q) {
          k++;
        }
        final p = lowest[k];
        distances[start + q * step] = (q - p) * (q - p) + line[p];
      }
    }
  }
  for (var i = 0; i < distances.length; i++) {
    distances[i] = math.sqrt(distances[i]);
  }
  return distances;
}
