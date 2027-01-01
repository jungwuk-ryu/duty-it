import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/small_photo.dart';

/// Finds the thing somebody drew a line around on a photo, with nothing but
/// the colours to go by.
///
/// What is outside of the line shows how the ground looks. What is inside and
/// does not look like that is the thing.
abstract final class OutlineCut {
  /// How large the part of the photo is that is looked at: about as large as
  /// the picture that is made of it.
  static const _side = 256;

  /// Just what is inside of [outline], whose places are pixels of the photo.
  /// Null where that is next to nothing.
  static CutMask? drawn(
    List<(double x, double y)> outline, {
    required int width,
    required int height,
  }) {
    final path = _even(outline);
    if (path == null) return null;
    // Where the thing goes on beyond the photo the line runs along its edge,
    // and all up to there is meant.
    final reach = math.max(width, height) * .03;
    double pastEdge(double at, int size) => at < reach
        ? -reach
        : at > size - reach
        ? size + reach
        : at;
    final parts = _filled(
      [for (final (x, y) in path) (pastEdge(x, width), pastEdge(y, height))],
      width,
      height,
    );
    final mask = CutMask(parts, width: width, height: height);
    return mask.size < _leastSize(width, height) ? null : mask;
  }

  /// The thing inside of [outline]. Where none can be told from its ground it
  /// is all that is inside.
  static CutMask? snapped(Pixels photo, List<(double x, double y)> outline) {
    final Pixels(:width, :height) = photo;
    final whole = drawn(outline, width: width, height: height);
    final box = whole?.bounds;
    if (whole == null || box == null) return null;
    final room = math.max(8, math.max(box.width, box.height) * 14 ~/ 100);
    final around = PixelBox(
      math.max(0, box.left - room),
      math.max(0, box.top - room),
      math.min(width, box.right + room),
      math.min(height, box.bottom + room),
    );
    final small = SmallPhoto.of(photo, around, _side);
    final isIn = _thingIn(small, small.under(whole));
    if (isIn == null) return whole;
    final parts = small.enlarged(isIn, photo);
    final mask = CutMask(parts, width: width, height: height);
    return mask.size < _leastSize(width, height) ? whole : mask;
  }

  static const _rounds = 5;

  /// What of [inside] is the thing. Null where nothing stands out.
  static Uint8List? _thingIn(SmallPhoto small, Uint8List inside) {
    int sizeOf(Uint8List isIn) => isIn.fold(0, (sum, value) => sum + value);
    final count = small.count;
    final insides = sizeOf(inside);
    // Without any ground in sight there is nothing to tell it from.
    if (insides < 60 || count - insides < 60) return null;
    final known = Uint8List.fromList([
      for (final value in inside) value == 1 ? Known.nothing : Known.out,
    ]);
    var isIn = inside;
    for (var round = 0; round < _rounds; round++) {
      final next = small.part(isIn, known);
      if (sizeOf(next) < insides * .08) return null;
      var changes = 0;
      for (var i = 0; i < count; i++) {
        if (next[i] != isIn[i]) changes++;
      }
      isIn = next;
      if (changes < count / 1000) break;
    }
    return small.tidied(isIn);
  }

  static int _leastSize(int width, int height) => width * height ~/ 2000;

  /// The line in even steps and without the shaking of a hand.
  static List<(double, double)>? _even(List<(double x, double y)> outline) {
    if (outline.length < 3) return null;
    final closed = [...outline, outline.first];
    var length = 0.0;
    double gap(int i) {
      final (x, y) = closed[i];
      final (u, v) = closed[i + 1];
      return math.sqrt((u - x) * (u - x) + (v - y) * (v - y));
    }

    for (var i = 0; i < outline.length; i++) {
      length += gap(i);
    }
    if (length < 12) return null;
    const count = 180;
    final step = length / count;
    final steps = <(double, double)>[];
    var passed = 0.0;
    for (var i = 0; i < outline.length; i++) {
      final along = gap(i);
      final (x, y) = closed[i];
      final (u, v) = closed[i + 1];
      while (steps.length < count && steps.length * step <= passed + along) {
        final t = along == 0 ? 0 : (steps.length * step - passed) / along;
        steps.add((x + (u - x) * t, y + (v - y) * t));
      }
      passed += along;
    }
    final n = steps.length;
    return [
      for (var i = 0; i < n; i++)
        () {
          var x = 0.0, y = 0.0;
          for (var j = -2; j <= 2; j++) {
            final (u, v) = steps[(i + j + n) % n];
            x += u / 5;
            y += v / 5;
          }
          return (x, y);
        }(),
    ];
  }

  /// All that the line goes around, with soft edges.
  static Uint8List _filled(List<(double, double)> path, int width, int height) {
    const fine = 4;
    final parts = Uint8List(width * height);
    final line = Float32List(width);
    for (var y = 0; y < height; y++) {
      line.fillRange(0, width, 0);
      var isEmpty = true;
      for (var part = 0; part < fine; part++) {
        final at = y + (part + .5) / fine;
        // Where the path crosses this height, and whether it goes down there.
        final crossings = <(double, int)>[];
        for (var i = 0; i < path.length; i++) {
          final (x0, y0) = path[i];
          final (x1, y1) = path[(i + 1) % path.length];
          if (y0 <= at == y1 <= at) continue;
          crossings.add((
            x0 + (at - y0) * (x1 - x0) / (y1 - y0),
            y1 > y0 ? 1 : -1,
          ));
        }
        crossings.sort((a, b) => a.$1.compareTo(b.$1));
        var turns = 0;
        for (var i = 0; i + 1 < crossings.length; i++) {
          turns += crossings[i].$2;
          // A line that crosses itself still goes around both parts.
          if (turns == 0) continue;
          final from = crossings[i].$1.clamp(0.0, width.toDouble());
          final to = crossings[i + 1].$1.clamp(0.0, width.toDouble());
          for (var x = from.floor(); x < to; x++) {
            line[x] += math.min(x + 1, to) - math.max(x, from);
            isEmpty = false;
          }
        }
      }
      if (isEmpty) continue;
      for (var x = 0; x < width; x++) {
        parts[y * width + x] = (line[x] * 255 / fine).round().clamp(0, 255);
      }
    }
    return parts;
  }
}
