import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/pixels.dart';

/// Which part of a photo is one thing: 255 where a pixel is all of it, 0 where
/// it is none.
class CutMask {
  CutMask(this.parts, {required this.width, required this.height})
    : assert(parts.length == width * height);

  final Uint8List parts;
  final int width;
  final int height;

  late final PixelBox? bounds = PixelBox.around(
    width,
    height,
    (at) => parts[at] > 24,
  );

  /// How many pixels are the thing.
  late final int size = parts.where((part) => part > 127).length;

  bool holds(int x, int y) =>
      x >= 0 && y >= 0 && x < width && y < height && parts[y * width + x] > 127;

  /// Whether the thing is at [x] and [y] or no further from there than
  /// [reach].
  bool isNear(int x, int y, int reach) {
    for (var dy = -reach; dy <= reach; dy++) {
      for (var dx = -reach; dx <= reach; dx++) {
        if (dx * dx + dy * dy <= reach * reach && holds(x + dx, y + dy)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Whether the two things are no further apart than [reach].
  bool touches(CutMask other, {required int reach}) {
    final (mine, theirs) = (bounds, other.bounds);
    if (mine == null || theirs == null) return false;
    final left = math.max(mine.left, theirs.left - reach);
    final right = math.min(mine.right, theirs.right + reach);
    final top = math.max(mine.top, theirs.top - reach);
    final bottom = math.min(mine.bottom, theirs.bottom + reach);
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        // Only from the edge is there a way to somewhere else.
        if (holds(x, y) && _isEdge(x, y) && other.isNear(x, y, reach)) {
          return true;
        }
      }
    }
    return false;
  }

  bool _isEdge(int x, int y) =>
      !holds(x - 1, y) ||
      !holds(x + 1, y) ||
      !holds(x, y - 1) ||
      !holds(x, y + 1);

  /// All of [masks], which are of the same photo, as one thing. Where the soft
  /// edges of two meet they make up a whole, so that no seam is left.
  static CutMask joined(List<CutMask> masks) {
    if (masks case [final only]) return only;
    final parts = Uint8List.fromList(masks.first.parts);
    for (final mask in masks.skip(1)) {
      for (var i = 0; i < parts.length; i++) {
        parts[i] = math.min(255, parts[i] + mask.parts[i]);
      }
    }
    return CutMask(parts, width: masks.first.width, height: masks.first.height);
  }

  /// The thing by itself in the middle of a square, [side] pixels wide with
  /// [margin] around it. Null where there is nothing.
  Pixels? cutOut(Pixels photo, {required int side, required int margin}) {
    assert(photo.width == width && photo.height == height);
    final box = bounds;
    if (box == null) return null;
    final scale = (side - 2 * margin) / math.max(box.width, box.height);
    final (across, acrossFrom) = _weights(box.left, box.width, scale, side);
    final (down, downFrom) = _weights(box.top, box.height, scale, side);

    // Across first, each colour as much as its pixel is the thing: what lies
    // behind leaves no seam.
    final from = math.max(0, downFrom.first);
    final to = math.min(height, downFrom.last + down.last.length);
    final narrow = Float32List(side * (to - from) * 4);
    for (var y = from, out = 0; y < to; y++) {
      for (var i = 0; i < side; i++, out += 4) {
        final weights = across[i];
        var r = 0.0, g = 0.0, b = 0.0, a = 0.0;
        for (var j = 0; j < weights.length; j++) {
          final x = acrossFrom[i] + j;
          if (x < 0 || x >= width) continue;
          final at = y * width + x;
          final weight = weights[j] * parts[at];
          if (weight == 0) continue;
          r += photo.bytes[at * 4] * weight;
          g += photo.bytes[at * 4 + 1] * weight;
          b += photo.bytes[at * 4 + 2] * weight;
          a += weight;
        }
        narrow[out] = r;
        narrow[out + 1] = g;
        narrow[out + 2] = b;
        narrow[out + 3] = a;
      }
    }
    final cut = Pixels.empty(side, side);
    for (var j = 0, out = 0; j < side; j++) {
      final weights = down[j];
      for (var i = 0; i < side; i++, out += 4) {
        var r = 0.0, g = 0.0, b = 0.0, a = 0.0;
        for (var k = 0; k < weights.length; k++) {
          final y = downFrom[j] + k;
          if (y < from || y >= to) continue;
          final at = ((y - from) * side + i) * 4;
          final weight = weights[k];
          r += narrow[at] * weight;
          g += narrow[at + 1] * weight;
          b += narrow[at + 2] * weight;
          a += narrow[at + 3] * weight;
        }
        if (a < .5) continue;
        cut.bytes[out] = (r / a).round().clamp(0, 255);
        cut.bytes[out + 1] = (g / a).round().clamp(0, 255);
        cut.bytes[out + 2] = (b / a).round().clamp(0, 255);
        cut.bytes[out + 3] = a.round().clamp(0, 255);
      }
    }
    return cut;
  }

  /// How much the pixels of a line count for each of the [side] they become,
  /// and which is the first that does. [length] of them, from [start] on, end
  /// up in the middle, [scale] times as large.
  static (List<Float32List>, Int32List) _weights(
    int start,
    int length,
    double scale,
    int side,
  ) {
    final reach = math.max(1.0, 1 / scale);
    final offset = (side - length * scale) / 2;
    final firsts = Int32List(side);
    final all = <Float32List>[];
    for (var i = 0; i < side; i++) {
      final center = start + (i + .5 - offset) / scale - .5;
      final first = (center - reach).ceil();
      final last = (center + reach).floor();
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
}
