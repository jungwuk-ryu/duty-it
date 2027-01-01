import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
import 'package:duty_it/app/core/duty/capture/table_lattice.dart';
import 'package:duty_it/app/core/duty/capture/table_lines.dart';

/// Pixels next to each other, [from] the first up [to] the one after the last.
typedef _Run = ({int from, int to});

/// The rows and columns of a roster on a screen that has each duty on a tile of
/// its own. There may be no line between them, or one so faint that it is lost
/// next to them. But there is always a gap, and all of it has one colour, be it
/// that of the ground or that of a line.
class TableTiles {
  TableTiles._(this._photo) : _luma = Uint8List(_photo.width * _photo.height) {
    final bytes = _photo.bytes;
    for (var i = 0, at = 0; i < _luma.length; i++, at += 4) {
      _luma[i] =
          (bytes[at] * 77 + bytes[at + 1] * 150 + bytes[at + 2] * 29) >> 8;
    }
  }

  final CaptureImage _photo;

  /// How light each pixel is.
  final Uint8List _luma;

  /// Null where the tiles on [photo] make up no month.
  static TableLattice? latticeOf(CaptureImage photo) =>
      TableTiles._(photo)._lattice();

  /// How much two pixels of one ground differ at most. A picture that was made
  /// smaller has a little of the tiles in between them.
  static const _alike = 12;

  TableLattice? _lattice() {
    final CaptureImage(:width, :height) = _photo;
    final gaps = _runs(_evenAcross(), least: _evenColumn);
    if (gaps.isEmpty) return null;
    final usual = medianOf([for (final (:from, :to) in gaps) to - from + 0.0]);
    final upright = [
      for (final (:from, :to) in gaps)
        // Beside the table there may be nothing for a while.
        if (to - from > usual * 1.8) ...[
          from + usual / 2,
          to - usual / 2,
        ] else
          (from + to) / 2,
    ];
    TableLattice? fit(List<double> level) => TableLattice.fit(
      [for (final row in level) TableLine.level(row, length: width)],
      [for (final edge in upright) TableLine.level(edge, length: height)],
      width: width,
      height: height,
    );

    // What the columns are is known by any rows at all.
    final columns = fit([for (var i = 1; i < 4; i++) height * i / 4])?.edges;
    if (columns == null) return null;
    final rows = _rows(columns);
    return rows == null ? null : fit(rows);
  }

  static const _evenColumn = .7;

  /// How much of each column of pixels has one colour.
  Float64List _evenAcross() {
    final CaptureImage(:width, :height) = _photo;
    final shares = Float64List(width);
    final counts = Uint32List(256);
    final looked = (height / 2).ceil();
    for (var x = 0; x < width; x++) {
      counts.fillRange(0, 256, 0);
      for (var y = 0; y < height; y += 2) {
        counts[_luma[y * width + x]]++;
      }
      shares[x] = _mostAlike(counts) / looked;
    }
    return shares;
  }

  /// How many of [counts] are within a span that is taken for one colour.
  static int _mostAlike(Uint32List counts) {
    var most = 0;
    var sum = 0;
    for (var level = 0; level < counts.length; level++) {
      sum += counts[level];
      if (level > _alike) sum -= counts[level - _alike - 1];
      most = math.max(most, sum);
    }
    return most;
  }

  /// Where [shares] are [least] or more.
  static List<_Run> _runs(Float64List shares, {required double least}) {
    final runs = <_Run>[];
    for (var i = 0; i < shares.length; i++) {
      if (shares[i] < least) continue;
      final from = i;
      while (i < shares.length && shares[i] >= least) {
        i++;
      }
      runs.add((from: from, to: i));
    }
    return runs;
  }

  /// Where the rows begin and end, between the [columns].
  List<double>? _rows(List<double> columns) {
    final height = _photo.height;
    final gap = (columns.last - columns.first) / (columns.length - 1);
    final gaps = _runs(_evenDown(columns, gap), least: _evenRow);
    // What stands between them: tiles and writing.
    final parts = <_Run>[
      for (var i = 0; i <= gaps.length; i++)
        (
          from: i == 0 ? 0 : gaps[i - 1].to,
          to: i == gaps.length ? height : gaps[i].from,
        ),
    ].where((part) => part.to > part.from).toList();
    if (parts.isEmpty) return null;
    // Rows of tiles are of one height, and that is the usual one.
    final high = medianOf([for (final (:from, :to) in parts) to - from + 0.0]);
    bool isRow(_Run part) {
      final own = part.to - part.from;
      return own > gap * .25 && own > high * .5 && own < gap * 2.5;
    }

    final first = parts.indexWhere(isRow);
    if (parts.where(isRow).length < 3) return null;
    final last = parts.lastIndexWhere(isRow);
    // Nothing beyond the table comes closer to it than a tile is high.
    double between(int before, int after) {
      final end = before < 0 ? 0 : parts[before].to;
      final start = after >= parts.length ? height : parts[after].from;
      return (end + start) / 2;
    }

    return [
      math.max(between(first - 1, first), parts[first].from - gap * .3),
      for (var i = first + 1; i <= last; i++) between(i - 1, i),
      math.min(between(last, last + 1), parts[last].to + gap * .3),
    ];
  }

  static const _evenRow = .85;

  /// How many of the [columns] are at each height just as they are beside their
  /// gap. The weekend may be tinted from top to bottom.
  Float64List _evenDown(List<double> columns, double gap) {
    final CaptureImage(:width, :height) = _photo;
    final shares = Float64List(height);
    for (var y = 0; y < height; y++) {
      var alike = 0;
      var looked = 0;
      for (var i = 0; i + 1 < columns.length; i++) {
        final (left, right) = (columns[i], columns[i + 1]);
        for (var share = .25; share < .8; share += .05) {
          final x = (left + (right - left) * share).round();
          if (x < 0 || x >= width) continue;
          looked++;
          final isAlike = [left + 2, right - 2].any((edge) {
            final beside = edge.round().clamp(0, width - 1);
            return (_luma[y * width + x] - _luma[y * width + beside]).abs() <=
                _alike;
          });
          if (isAlike) alike++;
        }
      }
      shares[y] = looked == 0 ? 0 : alike / looked;
    }
    return shares;
  }
}
