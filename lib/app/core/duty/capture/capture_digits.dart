import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// A patch of pixels that hang together, all darker or all lighter than what
/// is around them.
class InkBlob {
  const InkBlob(this.id, this.box, this.size, {required this.isDark});

  final int id;
  final CaptureBox box;

  /// How many pixels it has.
  final int size;
  final bool isDark;
}

/// The ink on a picture, whatever is light on dark or dark on light.
class CaptureInk {
  CaptureInk._(this.image, this.luma, this.owners, this.blobs);

  factory CaptureInk.of(CaptureImage image) {
    final width = image.width;
    final height = image.height;
    final bytes = image.bytes;
    final size = width * height;
    final luma = Uint8List(size);
    for (var i = 0, at = 0; i < size; i++, at += 4) {
      luma[i] =
          (bytes[at] * 77 + bytes[at + 1] * 150 + bytes[at + 2] * 29) >> 8;
    }

    // Sums over any box of the picture in four looks.
    final sums = Uint32List((width + 1) * (height + 1));
    for (var y = 0; y < height; y++) {
      var row = 0;
      for (var x = 0; x < width; x++) {
        row += luma[y * width + x];
        sums[(y + 1) * (width + 1) + x + 1] =
            sums[y * (width + 1) + x + 1] + row;
      }
    }

    // 1 for darker, 2 for lighter than the mean around it.
    final sides = Uint8List(size);
    for (var y = 0; y < height; y++) {
      final top = math.max(0, y - _reach) * (width + 1);
      final bottom = math.min(height, y + _reach + 1) * (width + 1);
      final rows = math.min(height, y + _reach + 1) - math.max(0, y - _reach);
      for (var x = 0; x < width; x++) {
        final left = math.max(0, x - _reach);
        final right = math.min(width, x + _reach + 1);
        final mean =
            (sums[bottom + right] -
                sums[top + right] -
                sums[bottom + left] +
                sums[top + left]) /
            (rows * (right - left));
        final off = luma[y * width + x] - mean;
        sides[y * width + x] = off < -_leastOff
            ? 1
            : off > _leastOff
            ? 2
            : 0;
      }
    }

    final owners = Int32List(size);
    final stack = Int32List(size);
    final blobs = <InkBlob>[];
    for (var start = 0; start < size; start++) {
      final side = sides[start];
      if (side == 0 || owners[start] != 0) continue;
      final id = blobs.length + 1;
      var left = width, top = height, right = 0, bottom = 0, count = 0;
      var depth = 0;
      stack[depth++] = start;
      owners[start] = id;
      while (depth > 0) {
        final at = stack[--depth];
        final x = at % width;
        final y = at ~/ width;
        count++;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
        for (var v = y - 1; v <= y + 1; v++) {
          if (v < 0 || v >= height) continue;
          for (var u = x - 1; u <= x + 1; u++) {
            if (u < 0 || u >= width) continue;
            final next = v * width + u;
            if (sides[next] != side || owners[next] != 0) continue;
            owners[next] = id;
            stack[depth++] = next;
          }
        }
      }
      blobs.add(
        InkBlob(
          id,
          CaptureBox(left, top, right + 1, bottom + 1),
          count,
          isDark: side == 1,
        ),
      );
    }
    return CaptureInk._(image, luma, owners, blobs);
  }

  /// How far around a pixel its ground is looked for, and how much it has to
  /// stand out from that.
  static const _reach = 26;
  static const _leastOff = 15;

  final CaptureImage image;

  /// How light each pixel is.
  final Uint8List luma;

  /// The [InkBlob.id] each pixel belongs to, 0 for the ground.
  final Int32List owners;
  final List<InkBlob> blobs;
}

/// A blob that may be a digit, or two that touch.
class CaptureDigit {
  const CaptureDigit({
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    required this.value,
    required this.score,
    required this.blob,
    this.second,
  });

  final int left;
  final int right;
  final int top;
  final int bottom;

  /// Null where it looks like no digit.
  final int? value;
  final double score;
  final int blob;

  /// The digit on its right that it runs into.
  final CaptureDigit? second;

  int get height => bottom - top;

  /// The digits among [ink]. Smaller ones than [least] are left out: what is
  /// read on a whole calendar is no smaller than its dates. One that looks like
  /// a digit by [surely] or less is taken for none.
  static List<CaptureDigit> read(
    CaptureInk ink,
    CaptureGlyphs glyphs, {
    double? least,
    double surely = .55,
  }) {
    final digits = <CaptureDigit>[];
    final width = ink.image.width;
    final lowest = least ?? width * .0095;
    for (final blob in ink.blobs) {
      final box = blob.box;
      final w = box.width;
      final h = box.height;
      if (h < lowest || h > width * .075) continue;
      if (w < h * .1 || w > h * 1.75 || blob.size < w * h * .14) continue;
      final get = _inkOf(ink, blob);

      CaptureDigit one(int left, int right, {bool isSure = false}) {
        final read = glyphs.digit(
          normalized(
            shrink(
              get,
              left,
              box.top,
              right,
              box.bottom,
              CaptureGlyphs.digitWidth,
              CaptureGlyphs.digitHeight,
            ),
          ),
          (right - left) / h,
        );
        return CaptureDigit(
          left: left,
          right: right,
          top: box.top,
          bottom: box.bottom,
          value: isSure || read.score > surely ? read.value : null,
          score: read.score,
          blob: blob.id,
        );
      }

      if (w <= h * 1.02) digits.add(one(box.left, box.right));
      if (w <= h * .82) continue;

      // Two digits may have grown together: cut where the ink is thinnest.
      var cut = -1;
      var thinnest = double.infinity;
      for (var x = (w * .28).floor(); x < w * .72; x++) {
        var sum = 0.0;
        for (var y = box.top; y < box.bottom; y++) {
          sum += get(box.left + x, y);
        }
        if (sum < thinnest) {
          thinnest = sum;
          cut = x;
        }
      }
      if (cut < 0 || thinnest >= h * .45) continue;
      final first = one(box.left, box.left + cut, isSure: true);
      final second = one(
        box.left + cut + (thinnest < .6 ? 1 : 0),
        box.right,
        isSure: true,
      );
      if (first.score <= .6 || second.score <= .6) continue;
      digits.add(
        CaptureDigit(
          left: first.left,
          right: first.right,
          top: first.top,
          bottom: first.bottom,
          value: first.value,
          score: first.score,
          blob: first.blob,
          second: second,
        ),
      );
    }
    return digits;
  }

  /// How strongly the pixels of [blob] stand out, 1 for the strongest. What
  /// belongs to another blob counts as ground.
  static InkAt _inkOf(CaptureInk ink, InkBlob blob) {
    final CaptureInk(:image, :luma, :owners) = ink;
    final width = image.width;
    final box = blob.box;
    var ground = 0;
    var seen = 0;
    for (var x = box.left - 2; x < box.right + 2; x++) {
      if (x < 0 || x >= width) continue;
      for (final y in [box.top - 2, box.bottom + 1]) {
        if (y < 0 || y >= image.height) continue;
        ground += luma[y * width + x];
        seen++;
      }
    }
    final around = seen == 0 ? 0.0 : ground / seen;
    var strongest = blob.isDark ? 255 : 0;
    for (var y = box.top; y < box.bottom; y++) {
      for (var x = box.left; x < box.right; x++) {
        if (owners[y * width + x] != blob.id) continue;
        final value = luma[y * width + x];
        if (blob.isDark ? value < strongest : value > strongest) {
          strongest = value;
        }
      }
    }
    final range = strongest - around == 0 ? 1.0 : strongest - around;
    return (x, y) {
      final at = y * width + x;
      final owner = owners[at];
      if (owner != 0 && owner != blob.id) return 0;
      return ((luma[at] - around) / range).clamp(0.0, 1.0);
    };
  }
}

/// A number that may be a date.
class CaptureNumber {
  const CaptureNumber({
    required this.value,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    required this.height,
    required this.score,
    required this.blobs,
  });

  final int value;
  final int left;
  final int right;
  final int top;
  final int bottom;
  final int height;

  /// How sure the least sure of its digits is.
  final double score;
  final List<int> blobs;
}

/// A year in the title.
class CaptureYear {
  const CaptureYear({
    required this.value,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    required this.height,
    required this.rest,
  });

  final int value;
  final int left;
  final int right;
  final int top;
  final int bottom;
  final int height;

  /// The digits that follow without a gap, as in `202612`.
  final String rest;
}

/// The numbers on a picture.
class CaptureNumbers {
  const CaptureNumbers(this.dates, this.years, this.padded);

  factory CaptureNumbers.of(List<CaptureDigit> digits) {
    final dates = <CaptureNumber>[];
    final padded = <CaptureNumber>[];
    final years = <CaptureYear>[];
    final single = sortedBy(
      digits.where((digit) => digit.value != null && digit.second == null),
      (digit) => digit.left,
    );

    final next = <CaptureDigit, CaptureDigit>{};
    final hasOneBefore = <CaptureDigit>{};
    for (final digit in single) {
      CaptureDigit? nearest;
      for (final other in single) {
        if (identical(other, digit) || !_areNeighbours(digit, other)) continue;
        if (nearest == null || other.left < nearest.left) nearest = other;
      }
      if (nearest != null && hasOneBefore.add(nearest)) next[digit] = nearest;
    }

    for (final digit in single) {
      if (hasOneBefore.contains(digit)) continue;
      final chain = [digit];
      while (next[chain.last] != null && chain.length < 9) {
        chain.add(next[chain.last]!);
      }
      if (chain.length >= 4) {
        final text = chain.map((digit) => digit.value).join();
        final match = _year.firstMatch(text);
        if (match != null) {
          years.add(
            CaptureYear(
              value: int.parse(match[0]!),
              left: chain[match.start].left,
              right: chain[match.start + 3].right,
              top: digit.top,
              bottom: digit.bottom,
              height: digit.height,
              rest: text.substring(match.end),
            ),
          );
        }
      }
      if (chain.length > 2) continue;
      final value = chain.fold(0, (sum, digit) => sum * 10 + digit.value!);
      if (value < 1 || value > 31) continue;
      final last = chain.last;
      (chain.length == 2 && chain.first.value == 0 ? padded : dates).add(
        CaptureNumber(
          value: value,
          left: digit.left,
          right: last.right,
          top: math.min(digit.top, last.top),
          bottom: math.max(digit.bottom, last.bottom),
          height: digit.height,
          score: math.min(digit.score, last.score),
          blobs: [for (final digit in chain) digit.blob],
        ),
      );
    }
    for (final digit in digits) {
      final second = digit.second;
      if (second == null) continue;
      final value = digit.value! * 10 + second.value!;
      if (value < 10 || value > 31) continue;
      dates.add(
        CaptureNumber(
          value: value,
          left: digit.left,
          right: second.right,
          top: digit.top,
          bottom: digit.bottom,
          height: digit.height,
          score: math.min(digit.score, second.score),
          blobs: [digit.blob],
        ),
      );
    }
    return CaptureNumbers(dates, years, padded);
  }

  static final _year = RegExp(r'20[12345]\d');

  /// Numbers from 1 to 31.
  final List<CaptureNumber> dates;
  final List<CaptureYear> years;

  /// Those written with a 0 before them, as months are.
  final List<CaptureNumber> padded;

  static bool _areNeighbours(CaptureDigit a, CaptureDigit b) {
    final gap = b.left - a.right;
    final h = a.height;
    return gap >= -h * .12 &&
        gap < h * .42 &&
        (a.bottom - b.bottom).abs() < h * .16 &&
        (a.top - b.top).abs() < h * .16;
  }
}
