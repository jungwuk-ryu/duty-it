import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
import 'package:duty_it/app/core/duty/capture/table_lines.dart';

/// Where a column or a row of a table begins. Each stands for a line of the
/// photo, or for one between two of them where it was not seen.
class _Edge {
  const _Edge(this._line) : _next = null, _share = 0, _off = 0;

  const _Edge.between(this._line, this._next, this._share) : _off = 0;

  /// As far beyond [outermost], a line that was seen, as [other] is before it.
  factory _Edge.beyond(_Edge outermost, _Edge other) {
    final line = outermost._line;
    final next = other._next;
    if (next == null) return _Edge.between(line, other._line, -1);
    return other._line == line
        ? _Edge.between(line, next, -other._share)
        : _Edge.between(line, other._line, other._share - 1);
  }

  /// Where the photo ends, as far from the nearest line as [_off].
  const _Edge.beside(this._line, this._off) : _next = null, _share = 0;

  final TableLine _line;
  final TableLine? _next;
  final double _share;
  final double _off;

  double at(double place) {
    final own = _line.at(place) + _off;
    final next = _next;
    return next == null ? own : own + (next.at(place) - own) * _share;
  }
}

/// The rows of a table on a photo and its columns of the same width, which are
/// those of the days and perhaps some beside them.
class TableLattice {
  TableLattice._(this._columns, this._rows, this._others, this.gap);

  /// By [level] lines, and by [upright] ones that say how far from the left
  /// they are at each height, on a photo that is [height] high. Null where they
  /// make up no month, nor what the edges of a photo left of one.
  static TableLattice? fit(
    List<TableLine> level,
    List<TableLine> upright, {
    required int width,
    required int height,
  }) {
    if (upright.length < _leastColumns || level.length < 3) return null;
    final busiest = _busiest(upright);
    final across = _distinct([
      for (final line in upright)
        if (line.left - TableLine.step <= busiest &&
            line.right + TableLine.step >= busiest)
          line,
    ], busiest);
    final seen = _evenlySpaced(across, busiest);
    if (seen == null) return null;
    final columns = _withSides(seen, busiest, width);

    double middleOf(double Function(TableLine line) value) => medianOf([
      for (final column in columns)
        if (column._next == null) value(column._line),
    ]);
    // An upright line is not always seen up to where it ends, and the row with
    // the dates is there.
    final (start, end) = (
      middleOf((line) => line.left),
      middleOf((line) => line.right),
    );
    final top = start - TableLine.step * 2.5;
    final bottom = end + TableLine.step;
    final left = columns.first.at(busiest);
    final right = columns.last.at(busiest);
    final middle = (left + right) / 2;
    final rows = _distinct([
      for (final line in level)
        if (line.at(middle) >= top &&
            line.at(middle) <= bottom &&
            math.min(line.right, right) - math.max(line.left, left) >
                (right - left) * .5)
          line,
    ], middle);
    if (rows.length < 3) return null;
    return TableLattice._(
      columns,
      _withEnds(rows, left, right, height, from: start, to: end),
      [
        for (final line in across)
          if (line.at(busiest) < left || line.at(busiest) > right) line,
      ],
      medianOf([
        for (var i = 1; i < columns.length; i++)
          columns[i].at(busiest) - columns[i - 1].at(busiest),
      ]),
    );
  }

  /// [rows], and the ones a capture cuts off right at the table's edge, so that
  /// no line is before or after them. The columns are seen [from] there on, or
  /// up [to] there.
  static List<_Edge> _withEnds(
    List<TableLine> rows,
    double left,
    double right,
    int height, {
    required double from,
    required double to,
  }) {
    final middle = (left + right) / 2;
    final usual = medianOf([
      for (var i = 1; i < rows.length; i++)
        rows[i].at(middle) - rows[i - 1].at(middle),
    ]);
    final (first, last) = (rows.first, rows.last);
    final above = math.min(first.at(left), first.at(right));
    final double below = height - math.max(last.at(left), last.at(right));
    bool isRow(double high) => high > usual * .7 && high < usual * 2.5;
    return [
      if (from <= TableLine.step && isRow(above)) _Edge.beside(first, -above),
      for (final row in rows) _Edge(row),
      if (to > height - TableLine.step * 3 && isRow(below))
        _Edge.beside(last, below),
    ];
  }

  /// [columns], and those the edge of the photo cuts through, where most of
  /// them is on it. Their other line is beyond that.
  static List<_Edge> _withSides(List<_Edge> columns, double height, int width) {
    final [first, second, ...] = columns;
    final (last, before) = (columns.last, columns[columns.length - 2]);
    bool isCut(double rest, double gap) => rest > gap * .6 && rest < gap * 1.03;
    return [
      if (isCut(first.at(height), second.at(height) - first.at(height)))
        _Edge.beyond(first, second),
      ...columns,
      if (isCut(width - last.at(height), last.at(height) - before.at(height)))
        _Edge.beyond(last, before),
    ];
  }

  /// A photo may show a third of a month and nothing else of it.
  static const _leastColumns = 10;

  final List<_Edge> _columns;
  final List<_Edge> _rows;

  /// The lines of the wider columns on either side.
  final List<TableLine> _others;

  /// How far apart the columns are on the photo.
  final double gap;

  /// How many columns and rows there are.
  int get columns => _columns.length - 1;
  int get rows => _rows.length - 1;

  /// How far from the left the columns begin at the top, and where the last one
  /// ends.
  List<double> get edges => [for (final column in _columns) column.at(0)];

  /// The row a place on the photo is in. Beyond the last one it is as many
  /// rows as there are, and -1 above the first.
  int rowAt(double x, double y) {
    var row = -1;
    while (row + 1 < _rows.length && _rows[row + 1].at(x) <= y) {
      row++;
    }
    return row;
  }

  /// Whether there is anything before [column] on the photo: some other column,
  /// or as much as a day takes.
  bool hasRoomBefore(int column) =>
      _columns[column].at(_rows[_rows.length ~/ 2].at(0)) > gap * .6;

  /// Whether the whole cell in [column] and [row] is on [photo].
  bool shows(CaptureImage photo, {required int column, required int row}) {
    for (final (x, y) in _cornersOf(column, row)) {
      if (x < 0 || y < 0 || x > photo.width || y > photo.height) return false;
    }
    return true;
  }

  /// How much of the cell in [column] and [row] is on [photo], from the left to
  /// the right of it. Null where nothing is, or a part is missing above or
  /// below.
  ({double from, double to})? partOn(
    CaptureImage photo, {
    required int column,
    required int row,
  }) {
    final [(ax, ay), (cx, cy), (bx, by), (dx, dy)] = _cornersOf(column, row);
    final slack = (cy - ay) * .12;
    if (math.min(ay, by) < -slack || math.max(cy, dy) > photo.height + slack) {
      return null;
    }
    var (from, to) = (0.0, 1.0);
    for (final (left, right) in [(ax, bx), (cx, dx)]) {
      from = math.max(from, -left / (right - left));
      to = math.min(to, (photo.width - left) / (right - left));
    }
    return from < to ? (from: from, to: to) : null;
  }

  /// Both on the left side of the cell in [column] and [row], then those on the
  /// right.
  List<(double, double)> _cornersOf(int column, int row) {
    // Beyond the last column it would be as wide as that.
    double Function(double y) edge(int column) => column < _columns.length
        ? _columns[column].at
        : (y) => _columns.last.at(y) * 2 - _columns[_columns.length - 2].at(y);
    return [
      for (final side in [edge(column), edge(column + 1)])
        for (final line in [_rows[row], _rows[row + 1]]) _corner(side, line.at),
    ];
  }

  /// The height at which most of [lines] are.
  static double _busiest(List<TableLine> lines) {
    var best = 0.0;
    var most = 0;
    for (final line in lines) {
      for (final place in [line.left + 1, line.right - 1]) {
        final count = lines
            .where((other) => other.left <= place && other.right >= place)
            .length;
        if (count > most) {
          most = count;
          best = place;
        }
      }
    }
    // Most are there at some other heights as well: takes the middle of them.
    var top = double.infinity;
    var bottom = 0.0;
    for (final line in lines) {
      for (final place in [line.left + 1, line.right - 1]) {
        final count = lines
            .where((other) => other.left <= place && other.right >= place)
            .length;
        if (count < most * .95) continue;
        top = math.min(top, place);
        bottom = math.max(bottom, place);
      }
    }
    return top <= bottom ? (top + bottom) / 2 : best;
  }

  /// [lines] in their order at [place], one of those that lie on each other.
  static List<TableLine> _distinct(List<TableLine> lines, double place) {
    final sorted = sortedBy(lines, (line) => line.at(place));
    final kept = <TableLine>[];
    for (final line in sorted) {
      if (kept.isEmpty || line.at(place) - kept.last.at(place) > 6) {
        kept.add(line);
      } else if (line.hits > kept.last.hits) {
        kept.last = line;
      }
    }
    return kept;
  }

  /// The most of [lines] that are as far apart as each other. A photo makes
  /// those nearer to it wider, but only little by little.
  static List<_Edge>? _evenlySpaced(List<TableLine> lines, double height) {
    final places = [for (final line in lines) line.at(height)];
    List<int?>? best;
    var most = 0.0;
    for (var i = 0; i + 1 < places.length; i++) {
      final gap = places[i + 1] - places[i];
      if (gap < 9 || gap > 140) continue;
      final before = _follow(places, i + 1, i, -1);
      final after = _follow(places, i, i + 1, 1);
      final run = [...before.reversed, i, i + 1, ...after];
      final seen = run.nonNulls.length;
      final score = seen - (run.length - seen) * 1.5;
      if (score <= most) continue;
      most = score;
      best = run;
    }
    if (best == null || best.nonNulls.length < _leastColumns) return null;
    final edges = <_Edge>[];
    for (var i = 0; i < best.length; i++) {
      if (best[i] case final seen?) {
        edges.add(_Edge(lines[seen]));
        continue;
      }
      var before = i, after = i;
      while (best[before] == null) {
        before--;
      }
      while (best[after] == null) {
        after++;
      }
      edges.add(
        _Edge.between(
          lines[best[before]!],
          lines[best[after]!],
          (i - before) / (after - before),
        ),
      );
    }
    return edges;
  }

  /// Goes on from [from] to [to] and further in steps of about that size. Null
  /// is a step without a line.
  static List<int?> _follow(
    List<double> places,
    int from,
    int to,
    int direction,
  ) {
    final run = <int?>[];
    var at = places[to];
    var gap = (at - places[from]).abs();
    var missed = 0;
    var next = to;
    while (true) {
      final expected = at + gap * direction;
      int? nearest;
      for (
        var i = next + direction;
        i >= 0 && i < places.length;
        i += direction
      ) {
        final off = (places[i] - expected).abs();
        if (nearest == null || off < (places[nearest] - expected).abs()) {
          nearest = i;
        }
      }
      if (nearest != null &&
          (places[nearest] - expected).abs() <= gap * .14 + 1) {
        final own = (places[nearest] - at).abs();
        gap = missed == 0 ? gap * .6 + own * .4 : gap;
        at = places[nearest];
        next = nearest;
        missed = 0;
        run.add(nearest);
        continue;
      }
      missed++;
      if (missed > 4) break;
      at = expected;
      run.add(null);
    }
    while (run.isNotEmpty && run.last == null) {
      run.removeLast();
    }
    return run;
  }

  /// Where the [column]th line crosses the [row]th one on the photo.
  (double, double) _corner(
    double Function(double y) column,
    double Function(double x) row,
  ) {
    var y = row(column(0));
    var x = column(y);
    for (var i = 0; i < 4; i++) {
      y = row(x);
      x = column(y);
    }
    return (x, y);
  }

  /// The table laid flat: the columns [from] up to [to], each [unit] wide, and
  /// the rows [top] up to [bottom]. With [beside] what stands to the left of
  /// them is there as well, as names are.
  FlatTable flatten(
    CaptureImage photo, {
    required int from,
    required int to,
    required int top,
    required int bottom,
    required int unit,
    bool beside = false,
  }) {
    final scale = unit / gap;
    final middle = _rows[(top + bottom) ~/ 2].at(_columns[from].at(0));
    final columns = <double Function(double y)>[];
    final edges = <double>[0];
    if (beside) {
      final first = _columns[from].at(middle);
      final others = sortedBy([
        for (final column in _columns.take(from)) column.at,
        for (final line in _others)
          if (line.at(middle) < first - gap * .3) line.at,
      ], (at) => at(middle));
      // With no line on the left it goes on for as long as a name is.
      if (others.isEmpty) others.add((y) => _columns[from].at(y) - gap * 4);
      // The edge of the photo may cut off the names, and the line before them
      // with that. The rows begin there all the same.
      final outermost = others.first;
      final more = outermost(middle) - _beginningOf(top, bottom);
      if (more > gap * 1.2) {
        others.insert(0, (y) => outermost(y) - math.min(more, gap * 6));
      }
      for (final (i, at) in others.indexed) {
        columns.add(at);
        final next = i + 1 < others.length ? others[i + 1] : _columns[from].at;
        edges.add(edges.last + (next(middle) - at(middle)) * scale);
      }
    }
    final first = columns.length;
    for (var i = from; i <= to; i++) {
      columns.add(_columns[i].at);
      if (i < to) edges.add(edges.last + unit);
    }

    double Function(double x) rowAt(int row) {
      if (row >= 0) return _rows[row].at;
      // Above the first line, as high as the row under it.
      return (x) => _rows[0].at(x) - (_rows[1].at(x) - _rows[0].at(x));
    }

    final rows = [for (var row = top; row <= bottom; row++) rowAt(row)];
    // Rows further away are lower on the photo, and as much narrower.
    final center = _columns[(from + to) ~/ 2].at(middle);
    final heights = <double>[0];
    for (var i = 0; i + 1 < rows.length; i++) {
      final (y0, y1) = (rows[i](center), rows[i + 1](center));
      final wide =
          (_columns[to].at((y0 + y1) / 2) - _columns[from].at((y0 + y1) / 2)) /
          (to - from);
      heights.add(heights.last + ((y1 - y0) / wide * unit).clamp(4, unit * 6));
    }
    return FlatTable._(
      _drawn(photo, columns, edges, rows, heights),
      columns: [for (final edge in edges.skip(first)) edge.round()],
      rows: [for (final height in heights) height.round()],
    );
  }

  /// How far from the left the rows [top] up to [bottom] begin on the photo.
  double _beginningOf(int top, int bottom) => medianOf([
    for (final row in _rows.sublist(math.max(0, top), bottom + 1))
      row._line.left,
  ]);

  /// What is above the [row]th line, [width] pixels wide and up to [height]
  /// high. Null where nothing of it is on the photo. It is somewhat wider than
  /// the table: a title may begin before that, or the first line of the table
  /// was not seen.
  CaptureImage? above(
    CaptureImage photo, {
    required int row,
    required int width,
    required int height,
  }) {
    const before = .2;
    const whole = before + 1.05;
    final foot = _rows[row];
    final middle = foot.at(_columns[0].at(0));
    final sides = sortedBy([
      _columns.first.at,
      _columns.last.at,
      for (final line in _others) line.at,
    ], (at) => at(middle));
    final (left, right) = (sides.first, sides.last);
    final wide = right(middle) - left(middle);
    final scale = wide * whole / width;
    final high = math.min(height, (middle / scale).floor());
    if (high < 16) return null;
    final out = Uint8List(width * high * 4);
    for (var y = 0, at = 0; y < high; y++) {
      for (var x = 0; x < width; x++, at += 4) {
        final share = (x + .5) / width * whole - before;
        final base = foot.at(left(middle) + share * wide);
        final v = base - (high - y - .5) * scale;
        final (l, r) = (left(v), right(v));
        photo.sample(l + (r - l) * share, v, out, at);
      }
    }
    return CaptureImage(out, width: width, height: high);
  }

  /// Fills each cell between [edges] and [heights] with what is between the
  /// lines of the photo.
  CaptureImage _drawn(
    CaptureImage photo,
    List<double Function(double y)> columns,
    List<double> edges,
    List<double Function(double x)> rows,
    List<double> heights,
  ) {
    final width = edges.last.round();
    final height = heights.last.round();
    final corners = [
      for (final row in rows)
        [for (final column in columns) _corner(column, row)],
    ];
    final out = Uint8List(width * height * 4);
    for (var j = 0; j + 1 < rows.length; j++) {
      final y0 = heights[j].round();
      final y1 = heights[j + 1].round();
      for (var i = 0; i + 1 < columns.length; i++) {
        final x0 = edges[i].round();
        final x1 = edges[i + 1].round();
        final (ax, ay) = corners[j][i];
        final (bx, by) = corners[j][i + 1];
        final (cx, cy) = corners[j + 1][i];
        final (dx, dy) = corners[j + 1][i + 1];
        for (var y = y0; y < y1; y++) {
          final v = (y + .5 - y0) / (y1 - y0);
          final lx = ax + (cx - ax) * v;
          final ly = ay + (cy - ay) * v;
          final rx = bx + (dx - bx) * v;
          final ry = by + (dy - by) * v;
          var at = (y * width + x0) * 4;
          for (var x = x0; x < x1; x++, at += 4) {
            final u = (x + .5 - x0) / (x1 - x0);
            photo.sample(lx + (rx - lx) * u, ly + (ry - ly) * u, out, at);
          }
        }
      }
    }
    return CaptureImage(out, width: width, height: height);
  }
}

/// A table laid flat, so that every column is as wide as the others and every
/// row level.
class FlatTable {
  const FlatTable._(this.image, {required this.columns, required this.rows});

  final CaptureImage image;

  /// Where the columns of the days begin, and where the last one ends.
  final List<int> columns;
  final List<int> rows;

  CaptureBox cell(int column, int row) => CaptureBox(
    columns[column],
    rows[row],
    columns[column + 1],
    rows[row + 1],
  );
}
