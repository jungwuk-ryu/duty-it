import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_digits.dart';
import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// Where the dates stand in their cells.
enum DateSide { center, left, right }

/// Seven columns and the weeks under them, found by asking which grid the
/// numbers on the picture fit best.
class CaptureGrid {
  CaptureGrid._({
    required this.side,
    required this.columnWidth,
    required this.anchor,
    required this.firstColumn,
    required this.rowHeight,
    required this.dateHeight,
    required this.dates,
    required this.baselines,
  });

  final DateSide side;
  final double columnWidth;

  /// Where the dates of the first column stand.
  final double anchor;

  /// The column the 1st is in, from 0.
  final int firstColumn;

  /// How far apart the weeks are, taken all together.
  final double rowHeight;
  final double dateHeight;

  /// The numbers that fit, each with its column and week.
  final List<({CaptureNumber number, int column, int row})> dates;

  /// The foot of the dates of each week: weeks may differ in height.
  final List<double> baselines;

  int columnOf(int day) => (day - 1 + firstColumn) % 7;
  int rowOf(int day) => (day - 1 + firstColumn) ~/ 7;
  double anchorOf(int day) => anchor + columnOf(day) * columnWidth;
  double? baselineOf(int day) => baselines.elementAtOrNull(rowOf(day));

  double anchorIn(num left, num right) => switch (side) {
    DateSide.left => left.toDouble(),
    DateSide.right => right.toDouble(),
    DateSide.center => (left + right) / 2,
  };

  static CaptureGrid? fit(List<CaptureNumber> numbers, int width) {
    ({double score, CaptureGrid grid})? best;
    for (final side in DateSide.values) {
      double at(CaptureNumber number) => switch (side) {
        DateSide.left => number.left.toDouble(),
        DateSide.right => number.right.toDouble(),
        DateSide.center => (number.left + number.right) / 2,
      };

      final column = _columnWidth(numbers, at, width);
      if (column == null) continue;
      final phase = _phase([for (final n in numbers) at(n) % column], column);

      final onColumns = [
        for (final number in numbers)
          if ((at(number) - phase) / column case final place
              when (place - place.round()).abs() < .12)
            (number: number, column: place.round()),
      ];
      for (var first = -1; first < 3; first++) {
        final inside = [
          for (final date in onColumns)
            if (date.column - first case final column
                when column >= 0 && column < 7)
              (number: date.number, column: column),
        ];
        if (inside.length < 8) continue;
        int offsetOf(CaptureNumber number, int column) =>
            (column - (number.value - 1)) % 7;
        final votes = List.filled(7, 0);
        for (final date in inside) {
          votes[offsetOf(date.number, date.column)]++;
        }
        final likely = sortedBy([
          for (var i = 0; i < 7; i++) i,
        ], (i) => -votes[i]);
        for (final offset in likely.take(2)) {
          if (votes[offset] < 6) continue;
          final found = _withRows(
            [
              for (final date in inside)
                if (offsetOf(date.number, date.column) == offset)
                  (
                    number: date.number,
                    column: date.column,
                    row: (date.number.value - 1 + offset) ~/ 7,
                  ),
            ],
            side: side,
            anchor: phase + first * column,
            columnWidth: column,
            firstColumn: offset,
            width: width,
          );
          if (found != null && (best == null || found.score > best.score)) {
            best = found;
          }
        }
      }
    }
    return best?.grid;
  }

  /// The width most pairs of nearby dates agree on.
  static double? _columnWidth(
    List<CaptureNumber> numbers,
    double Function(CaptureNumber) at,
    int width,
  ) {
    final votes = <({double width, int weight})>[];
    for (final a in numbers) {
      for (final b in numbers) {
        final apart = b.value - a.value;
        if (apart < 1 || apart > 6) continue;
        if ((a.height - b.height).abs() > a.height * .2) continue;
        if ((a.bottom - b.bottom).abs() > a.height * .35) continue;
        final column = (at(b) - at(a)) / apart;
        if (column > width * .055 && column < width * .15) {
          votes.add((width: column, weight: apart));
        }
      }
    }
    if (votes.length < 6) return null;
    votes.sort((a, b) => a.width.compareTo(b.width));
    var from = 0, to = 0, most = -1;
    for (var i = 0; i < votes.length; i++) {
      var sum = 0, j = i;
      for (; j < votes.length && votes[j].width < votes[i].width * 1.022; j++) {
        sum += votes[j].weight;
      }
      if (sum > most) {
        most = sum;
        from = i;
        to = j;
      }
    }
    var sum = 0.0, weights = 0;
    for (final vote in votes.getRange(from, to)) {
      sum += vote.width * vote.weight;
      weights += vote.weight;
    }
    return sum / weights;
  }

  /// Where within a column most of [places] are.
  static double _phase(List<double> places, double column) {
    var most = 0, phase = 0.0;
    for (final place in places) {
      var count = 0, sum = 0.0;
      for (final other in places) {
        var off = other - place;
        if (off > column / 2) off -= column;
        if (off < -column / 2) off += column;
        if (off.abs() < column * .06) {
          count++;
          sum += off;
        }
      }
      if (count > most) {
        most = count;
        phase = place + sum / count;
      }
    }
    return phase % column;
  }

  static ({double score, CaptureGrid grid})? _withRows(
    List<({CaptureNumber number, int column, int row})> dates, {
    required DateSide side,
    required double anchor,
    required double columnWidth,
    required int firstColumn,
    required int width,
  }) {
    final gaps = <double>[];
    for (final a in dates) {
      for (final b in dates) {
        final rows = b.row - a.row;
        if (rows <= 0) continue;
        final height = a.number.height;
        if ((height - b.number.height).abs() >= height * .2) continue;
        final gap = (b.number.bottom - a.number.bottom) / rows;
        if (gap > width * .03 && gap < width * .5) gaps.add(gap);
      }
    }
    if (gaps.length < 4) return null;
    gaps.sort();
    var most = 0, rowHeight = 0.0;
    for (var i = 0; i < gaps.length; i++) {
      var j = i;
      while (j < gaps.length && gaps[j] < gaps[i] * 1.05 + 1) {
        j++;
      }
      if (j - i > most) {
        most = j - i;
        rowHeight = (gaps[i] + gaps[j - 1]) / 2;
      }
    }

    final feet = [
      for (final date in dates) date.number.bottom - date.row * rowHeight,
    ];
    var agreeing = 0, foot = 0.0;
    for (final y in feet) {
      final near = feet.where((z) => (z - y).abs() < rowHeight * .13).length;
      if (near > agreeing) {
        agreeing = near;
        foot = y;
      }
    }
    final onRows = [
      for (final (i, date) in dates.indexed)
        if ((feet[i] - foot).abs() < rowHeight * .2) date,
    ];
    final height = medianOf([
      for (final date in onRows) date.number.height.toDouble(),
    ]);
    // One number a day: the surest.
    final byDay = <int, ({CaptureNumber number, int column, int row})>{};
    for (final date in onRows) {
      if ((date.number.height - height).abs() >= height * .22) continue;
      final known = byDay[date.number.value];
      if (known == null || known.number.score < date.number.score) {
        byDay[date.number.value] = date;
      }
    }
    final kept = byDay.values.toList();
    final columns = {for (final date in kept) date.column};
    if ({for (final date in kept) date.row}.length < 3) return null;
    if (columns.length < 4) return null;

    double at(CaptureNumber number) => switch (side) {
      DateSide.left => number.left.toDouble(),
      DateSide.right => number.right.toDouble(),
      DateSide.center => (number.left + number.right) / 2,
    };
    var off = 0.0;
    for (final date in kept) {
      off += (at(date.number) - (anchor + date.column * columnWidth)).abs();
    }
    off = off / kept.length / columnWidth;
    return (
      score: kept.length + columns.length * .3 - off * 20,
      grid: CaptureGrid._(
        side: side,
        columnWidth: columnWidth,
        anchor: anchor,
        firstColumn: firstColumn,
        rowHeight: rowHeight,
        dateHeight: height,
        dates: kept,
        baselines: _baselines(kept, firstColumn, rowHeight),
      ),
    );
  }

  static List<double> _baselines(
    List<({CaptureNumber number, int column, int row})> dates,
    int firstColumn,
    double rowHeight,
  ) {
    final start = medianOf([
      for (final date in dates) date.number.bottom - date.row * rowHeight,
    ]);
    final baselines = <double>[];
    for (var row = 0; row < ((31 + firstColumn) / 7).ceil(); row++) {
      final feet = [
        for (final date in dates)
          if (date.row == row) date.number.bottom.toDouble(),
      ];
      baselines.add(
        feet.isNotEmpty
            ? medianOf(feet)
            : row > 0
            ? baselines[row - 1] + rowHeight
            : start,
      );
    }
    return baselines;
  }

  /// How much of the month has something the size of a date where the grid
  /// says one is.
  double presence(List<CaptureDigit> digits) {
    var found = 0;
    for (var day = 1; day <= 28; day++) {
      final x = anchorOf(day);
      final y = baselineOf(day)!;
      final h = dateHeight;
      final isThere = digits.any((digit) {
        if ((digit.bottom - y).abs() >= h * .3) return false;
        if ((digit.height - h).abs() >= h * .28) return false;
        return switch (side) {
          DateSide.left => (digit.left - x).abs() < h * .4,
          DateSide.right => (digit.right - x).abs() < h * .4,
          DateSide.center =>
            digit.left < x + h * .75 && digit.right > x - h * .75,
        };
      });
      if (isThere) found++;
    }
    return found / 28;
  }

  /// Reads the date of [day] again right where it should be, measured against
  /// the ground there. Empty where nothing can be read.
  String peek(CaptureImage image, CaptureGlyphs glyphs, int day) {
    final baseline = baselineOf(day);
    if (baseline == null || baseline > image.height + 2) return '';
    final h = dateHeight;
    final x = anchorOf(day);
    final (before, after) = switch (side) {
      DateSide.left => (.3, 1.75),
      DateSide.right => (1.75, .3),
      DateSide.center => (1.05, 1.05),
    };
    final box = CaptureBox(
      math.max(0, (x - h * before).round()),
      math.max(0, (baseline - h * 1.14).round()),
      math.min(image.width, (x + h * after).round()),
      math.min(image.height, (baseline + h * .16).round()),
    );
    final w = box.width;
    if (w < 6 || box.height < 8) return '';
    final ground = image.commonColor(box).color;
    final ink = [
      for (var y = box.top; y < box.bottom; y++)
        for (var x = box.left; x < box.right; x++) image.contrast(x, y, ground),
    ];
    final strongest = ink.reduce(math.max);
    if (strongest < 28) return '';
    final isInk = strongest * .42;

    final columns = [
      for (var x = 0; x < w; x++)
        [
          for (var y = 0; y < box.height; y++)
            if (ink[y * w + x] > isInk) 1,
        ].length,
    ];
    final runs = <(int, int)>[];
    var start = -1;
    for (var x = 0; x <= w; x++) {
      if (x < w && columns[x] > 0) {
        if (start < 0) start = x;
      } else if (start >= 0) {
        runs.add((start, x));
        start = -1;
      }
    }

    ({int value, double score, double aspect})? one(int left, int right) {
      var top = box.height, bottom = -1;
      for (var y = 0; y < box.height; y++) {
        for (var x = left; x < right; x++) {
          if (ink[y * w + x] <= isInk) continue;
          if (y < top) top = y;
          if (y > bottom) bottom = y;
        }
      }
      final height = bottom - top + 1;
      if (height < h * .72 || height > h * 1.3) return null;
      if (right - left < h * .1) return null;
      final aspect = (right - left) / height;
      final read = glyphs.digit(
        normalized(
          shrink(
            (x, y) => ink[y * w + x] / strongest,
            left,
            top,
            right,
            bottom + 1,
            CaptureGlyphs.digitWidth,
            CaptureGlyphs.digitHeight,
          ),
        ),
        aspect,
      );
      return (value: read.value, score: read.score, aspect: aspect);
    }

    final read = <({int value, double score, double aspect})>[];
    for (final (left, right) in runs) {
      final digit = one(left, right);
      if (digit == null) continue;
      if (digit.aspect > .86) {
        final from = left + ((right - left) * .3).floor();
        final to = left + (right - left) * .7;
        var cut = -1;
        for (var x = from; x < to; x++) {
          if (cut < 0 || columns[x] < columns[cut]) cut = x;
        }
        if (cut >= 0) {
          final first = one(left, cut);
          final second = one(cut + (columns[cut] > 0 ? 0 : 1), right);
          if (first != null && second != null) {
            read
              ..add(first)
              ..add(second);
            continue;
          }
        }
      }
      read.add(digit);
    }
    final sure = [
      for (final digit in read)
        if (digit.score > .42 && digit.aspect < 1.05) digit.value,
    ];
    return sure.length < 3 ? sure.join() : '';
  }
}
