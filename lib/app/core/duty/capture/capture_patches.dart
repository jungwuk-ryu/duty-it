import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_grid.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// The room of a day on the picture.
class CaptureCell {
  const CaptureCell(this.day, this.box, {required this.baseline});

  final int day;
  final CaptureBox box;

  /// The foot of its date.
  final double baseline;
}

/// Something in a cell: a filled area, or a line of writing on the ground.
class CapturePatch {
  CapturePatch(
    this.box, {
    required this.size,
    required this.isFill,
    this.color = CaptureColor.white,
  });

  final CaptureBox box;

  /// How many pixels it has.
  final int size;
  final bool isFill;

  /// Of a filled area.
  final CaptureColor color;

  /// How far its top is under the foot of the date, for a week's height.
  double top = 0;

  /// Whether it stands beside the date, or is the date.
  bool isOnDateLine = false;
}

/// What is in [cell], apart from the [ground] everything lies on.
class CellPatches {
  const CellPatches._(this.patches, this.tint);

  factory CellPatches.of(
    CaptureImage image,
    CaptureGrid grid,
    CaptureCell cell,
    CaptureColor ground,
  ) {
    final inset = (grid.columnWidth * .012).round();
    final box = CaptureBox(
      math.max(0, cell.box.left + inset),
      math.max(0, cell.box.top),
      math.min(image.width, cell.box.right - inset),
      cell.box.bottom,
    );
    if (box.width < 10 || box.height < 10) return const CellPatches._([], null);

    final fills = _fills(image, box, ground, grid.dateHeight);
    CapturePatch? tint;
    for (final fill in fills) {
      if (fill.box.width <= box.width * .86) continue;
      if (fill.box.height <= box.height * .62) continue;
      if (tint == null || fill.size > tint.size) tint = fill;
    }
    // Of areas over one another the largest.
    final kept = <CapturePatch>[];
    for (final fill in sortedBy(fills, (fill) => -fill.size)) {
      if (identical(fill, tint)) continue;
      final isCovered = kept.any(
        (other) =>
            fill.box.left >= other.box.left - 2 &&
            fill.box.right <= other.box.right + 2 &&
            fill.box.top >= other.box.top - 2 &&
            fill.box.bottom <= other.box.bottom + 2,
      );
      if (!isCovered) kept.add(fill);
    }
    final patches = [
      ...kept,
      ..._lines(
        image,
        box,
        tint?.color ?? ground,
        leastContrast: tint == null ? 42 : 46,
        without: kept,
        dateHeight: grid.dateHeight,
      ),
    ];
    for (final patch in patches) {
      patch
        ..top = (patch.box.top - cell.baseline) / grid.rowHeight
        ..isOnDateLine =
            patch.box.top < cell.baseline - grid.dateHeight * .35 &&
            patch.box.bottom >
                cell.baseline - grid.dateHeight + grid.dateHeight * .2;
    }
    return CellPatches._(patches, tint);
  }

  final List<CapturePatch> patches;

  /// What the whole cell is filled with.
  final CapturePatch? tint;

  /// Takes the colours off one by one, the most common first, and keeps those
  /// that lie together as an area.
  static List<CapturePatch> _fills(
    CaptureImage image,
    CaptureBox box,
    CaptureColor ground,
    double dateHeight,
  ) {
    final w = box.width;
    final h = box.height;
    final area = w * h;
    final bytes = image.bytes;
    final places = Int32List(area);
    final isUsed = Uint8List(area);
    final counts = Uint32List(4096);
    for (var y = 0, i = 0; y < h; y++) {
      for (var x = 0; x < w; x++, i++) {
        final at = ((y + box.top) * image.width + x + box.left) * 4;
        places[i] = at;
        if (image.contrastAt(at, ground) <= 13) {
          isUsed[i] = 1;
        } else {
          counts[image.shadeAt(at)]++;
        }
      }
    }

    final fills = <CapturePatch>[];
    final stack = Int32List(area);
    for (var layer = 0; layer < 6; layer++) {
      var shade = 0, count = 0;
      for (var i = 0; i < counts.length; i++) {
        if (counts[i] > count) {
          count = counts[i];
          shade = i;
        }
      }
      if (count < area * .006) break;
      counts[shade] = 0;
      var r = 0, g = 0, b = 0, n = 0;
      for (var i = 0; i < area; i++) {
        final at = places[i];
        if (isUsed[i] != 0 || image.shadeAt(at) != shade) continue;
        r += bytes[at];
        g += bytes[at + 1];
        b += bytes[at + 2];
        n++;
      }
      if (n == 0) continue;
      final color = CaptureColor(r / n, g / n, b / n);
      // 1 for what is of the colour, 2 once it has been counted.
      final state = Uint8List(area);
      for (var i = 0; i < area; i++) {
        if (isUsed[i] == 0 && image.contrastAt(places[i], color) <= 26) {
          state[i] = 1;
        }
      }
      for (var start = 0; start < area; start++) {
        if (state[start] != 1) continue;
        var left = w, top = h, right = 0, bottom = 0, depth = 0;
        r = g = b = n = 0;
        void visit(int i) {
          if (state[i] != 1) return;
          state[i] = 2;
          stack[depth++] = i;
        }

        visit(start);
        while (depth > 0) {
          final i = stack[--depth];
          final x = i % w;
          final y = i ~/ w;
          final at = places[i];
          n++;
          r += bytes[at];
          g += bytes[at + 1];
          b += bytes[at + 2];
          if (x < left) left = x;
          if (x > right) right = x;
          if (y < top) top = y;
          if (y > bottom) bottom = y;
          if (x > 0) visit(i - 1);
          if (x < w - 1) visit(i + 1);
          if (y > 0) visit(i - w);
          if (y < h - 1) visit(i + w);
        }
        final wide = right - left + 1;
        final high = bottom - top + 1;
        if (n < area * .012 || wide < w * .2 || high < dateHeight * .55) {
          continue;
        }
        if (n < wide * high * .38) continue;
        fills.add(
          CapturePatch(
            CaptureBox(
              box.left + left,
              box.top + top,
              box.left + right + 1,
              box.top + bottom + 1,
            ),
            size: n,
            isFill: true,
            color: CaptureColor(r / n, g / n, b / n),
          ),
        );
      }
      for (var i = 0; i < area; i++) {
        if (state[i] == 0) continue;
        isUsed[i] = 1;
        final own = image.shadeAt(places[i]);
        if (counts[own] > 0) counts[own]--;
      }
    }
    return fills;
  }

  static List<CapturePatch> _lines(
    CaptureImage image,
    CaptureBox box,
    CaptureColor ground, {
    required int leastContrast,
    required List<CapturePatch> without,
    required double dateHeight,
  }) {
    final w = box.width;
    final h = box.height;
    final isInk = Uint8List(w * h);
    final columns = Int32List(w);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final u = x + box.left;
        final v = y + box.top;
        if (image.contrast(u, v, ground) <= leastContrast) continue;
        final isCovered = without.any(
          (fill) =>
              u >= fill.box.left - 1 &&
              u < fill.box.right + 1 &&
              v >= fill.box.top - 1 &&
              v < fill.box.bottom + 1,
        );
        if (isCovered) continue;
        isInk[y * w + x] = 1;
        columns[x]++;
      }
    }
    // The lines of the calendar itself are no writing.
    for (var x = 0; x < w; x++) {
      if (columns[x] <= h * .8) continue;
      for (var y = 0; y < h; y++) {
        isInk[y * w + x] = 0;
      }
    }
    final hasInk = List.filled(h, false);
    for (var y = 0; y < h; y++) {
      var count = 0;
      for (var x = 0; x < w; x++) {
        count += isInk[y * w + x];
      }
      if (count > w * .86) {
        isInk.fillRange(y * w, (y + 1) * w, 0);
      } else {
        hasInk[y] = count > 0;
      }
    }

    final most = math.max(2, (dateHeight * .2).round());
    final lines = <CapturePatch>[];
    void add(int top, int bottom) {
      if (bottom - top < dateHeight * .5) return;
      var left = w, right = 0, count = 0;
      for (var y = top; y < bottom; y++) {
        for (var x = 0; x < w; x++) {
          if (isInk[y * w + x] == 0) continue;
          count++;
          if (x < left) left = x;
          if (x > right) right = x;
        }
      }
      if (right - left < dateHeight * .28) return;
      lines.add(
        CapturePatch(
          CaptureBox(
            box.left + left,
            box.top + top,
            box.left + right + 1,
            box.top + bottom,
          ),
          size: count,
          isFill: false,
        ),
      );
    }

    var start = -1, last = -1;
    for (var y = 0; y <= h; y++) {
      if (y < h && hasInk[y]) {
        if (start < 0) start = y;
        last = y;
      } else if (start >= 0 && (y - last > most || y == h)) {
        add(start, last + 1);
        start = -1;
      }
    }
    return lines;
  }
}

/// The writing of a patch: what it looks like and its colour.
class PatchWriting {
  const PatchWriting(this.shape, this.ink, {required this.box});

  /// Where it is, without a frame drawn around it.
  final CaptureBox box;
  final CaptureShape shape;
  final CaptureColor? ink;

  /// The writing in a filled area. Null for one that is empty.
  static PatchWriting? inside(CaptureImage image, CapturePatch fill) {
    final left = math.max(0, fill.box.left);
    final top = math.max(0, fill.box.top);
    final w = fill.box.right - left;
    final h = fill.box.bottom - top;
    final values = Float32List(w * h);
    var strongest = 0.0;
    final edge = math.max(1, (math.min(w, h) * .05).round());
    for (var y = edge; y < h - edge; y++) {
      for (var x = edge; x < w - edge; x++) {
        final value = image.contrast(x + left, y + top, fill.color);
        if (value <= 34) continue;
        values[y * w + x] = value;
        if (value > strongest) strongest = value;
      }
    }
    if (strongest < 40) return null;

    // What hangs on the edge in a corner is the ground beside it, for the area
    // may be as round as a pill. Letters that reach the edge stay.
    final isInk = strongest * .3;
    final radius = math.min(w, h) / 2;
    bool isCorner(int x, int y) {
      final dx = math.max(radius - x, x - (w - 1 - radius));
      final dy = math.max(radius - y, y - (h - 1 - radius));
      if (dx <= 0 || dy <= 0) return false;
      return dx * dx + dy * dy > (radius - 1.5) * (radius - 1.5);
    }

    final stack = <int>[
      for (var x = 0; x < w; x++) ...[edge * w + x, (h - 1 - edge) * w + x],
      for (var y = 0; y < h; y++) ...[y * w + edge, y * w + w - 1 - edge],
    ];
    while (stack.isNotEmpty) {
      final at = stack.removeLast();
      if (at < 0 || at >= values.length || values[at] <= isInk * .7) continue;
      final x = at % w;
      if (!isCorner(x, at ~/ w)) continue;
      values[at] = 0;
      if (x > 0) stack.add(at - 1);
      if (x < w - 1) stack.add(at + 1);
      stack
        ..add(at - w)
        ..add(at + w);
    }

    var x0 = w, y0 = h, x1 = -1, y1 = -1;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (values[y * w + x] <= isInk) continue;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
    if (x1 - x0 < 2 || y1 - y0 < 4) return null;
    final box = CaptureBox(left + x0, top + y0, left + x1 + 1, top + y1 + 1);
    return PatchWriting(
      CaptureShape.of(
        (x, y) => x < 0 || y < 0 || x >= w || y >= h
            ? 0
            : math.min(1, values[y * w + x] / strongest),
        x0,
        y0,
        x1 + 1,
        y1 + 1,
      ),
      _meanColor(
        image,
        box,
        (x, y) => values[(y - top) * w + x - left] > strongest * .75,
      ),
      box: box,
    );
  }

  /// The writing in [box], which lies on [ground]. A frame drawn around it is
  /// left out: what counts is what it frames.
  static PatchWriting on(
    CaptureImage image,
    CaptureBox box,
    CaptureColor ground,
  ) => _on(image, _framed(image, box, ground) ?? box, ground);

  /// Where the writing is within a line that goes all the way around. Null
  /// where there is none, or where nothing is inside, as in the letter O.
  static CaptureBox? _framed(
    CaptureImage image,
    CaptureBox box,
    CaptureColor ground,
  ) {
    final w = box.width;
    final h = box.height;
    if (w < 16 || h < 16) return null;
    final isInk = Uint8List(w * h);
    var strongest = 0.0;
    for (var y = box.top; y < box.bottom; y++) {
      for (var x = box.left; x < box.right; x++) {
        strongest = math.max(strongest, image.contrast(x, y, ground));
      }
    }
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (image.contrast(x + box.left, y + box.top, ground) >
            strongest * .3) {
          isInk[y * w + x] = 1;
        }
      }
    }

    // The frame is what the middle of every side is part of.
    int first(Iterable<int> places) =>
        places.firstWhere((at) => isInk[at] == 1, orElse: () => -1);
    final reach = math.max(3, h ~/ 8);
    final sides = [
      first([for (var y = 0; y < reach; y++) y * w + w ~/ 2]),
      first([for (var y = 0; y < reach; y++) (h - 1 - y) * w + w ~/ 2]),
      first([for (var x = 0; x < reach; x++) h ~/ 2 * w + x]),
      first([for (var x = 0; x < reach; x++) h ~/ 2 * w + w - 1 - x]),
    ];
    if (sides.contains(-1)) return null;
    final stack = [sides.first];
    isInk[sides.first] = 2;
    while (stack.isNotEmpty) {
      final at = stack.removeLast();
      final x = at % w;
      for (final next in [
        if (x > 0) at - 1,
        if (x < w - 1) at + 1,
        if (at >= w) at - w,
        if (at < w * (h - 1)) at + w,
      ]) {
        if (isInk[next] != 1) continue;
        isInk[next] = 2;
        stack.add(next);
      }
    }
    if (sides.any((at) => isInk[at] != 2)) return null;

    var left = w, top = h, right = -1, bottom = -1;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (isInk[y * w + x] != 1) continue;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
    }
    if (right - left < 4 || bottom - top < h * .2) return null;
    return CaptureBox(
      box.left + left,
      box.top + top,
      box.left + right + 1,
      box.top + bottom + 1,
    );
  }

  static PatchWriting _on(
    CaptureImage image,
    CaptureBox box,
    CaptureColor ground,
  ) {
    var strongest = 0.0;
    for (var y = box.top; y < box.bottom; y++) {
      for (var x = box.left; x < box.right; x++) {
        final value = image.contrast(x, y, ground);
        if (value > strongest) strongest = value;
      }
    }
    double ink(int x, int y) {
      if (x < 0 || y < 0 || x >= image.width || y >= image.height) return 0;
      final value = math.min(strongest, image.contrast(x, y, ground));
      return value < strongest * .16 ? 0 : value / strongest;
    }

    return PatchWriting(
      CaptureShape.of(ink, box.left, box.top, box.right, box.bottom),
      _meanColor(image, box, (x, y) => ink(x, y) > .78) ?? ground,
      box: box,
    );
  }

  static CaptureColor? _meanColor(
    CaptureImage image,
    CaptureBox box,
    bool Function(int x, int y) counts,
  ) {
    var r = 0, g = 0, b = 0, n = 0;
    for (var y = box.top; y < box.bottom; y++) {
      for (var x = box.left; x < box.right; x++) {
        if (!counts(x, y)) continue;
        final at = (y * image.width + x) * 4;
        r += image.bytes[at];
        g += image.bytes[at + 1];
        b += image.bytes[at + 2];
        n++;
      }
    }
    return n == 0 ? null : CaptureColor(r / n, g / n, b / n);
  }
}
