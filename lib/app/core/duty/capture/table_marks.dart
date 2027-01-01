import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
import 'package:duty_it/app/core/duty/capture/table_writing.dart';

/// A mark that cells of a table have in common, such as the letter N.
class TableMark {
  TableMark._();

  final cells = <TableCell>[];
  final _sum = Float32List(CaptureShape.length);

  /// What it looks like, taken from all that are it.
  late CaptureShape shape;

  /// How large it is in most cells.
  late double width;
  late double height;

  /// The colour of its tiles. Null for one on paper.
  CaptureColor? tile;

  /// Whether both are on tiles, of what surely is one colour.
  bool isOnSameTile(TableMark other) {
    final (own, its) = (tile, other.tile);
    return own != null && its != null && own.distanceTo(its) < tilesApart;
  }

  /// How far the colours of two tiles are from each other that are not the
  /// same.
  static const tilesApart = 30;

  /// Whether so few cells have it that it may be nothing but chance.
  bool isRare = false;

  /// Whether it is rare, and larger or smaller than what is printed otherwise.
  /// That may be a word of its own, or what a pen left of several others.
  bool isLarge = false;
  bool isSmall = false;
  late double _tint;

  /// How far most of its cells are from that.
  late double _tintSpread;

  void _add(TableCell cell) {
    cells.add(cell);
    final values = cell.writing.shape.values;
    for (var i = 0; i < values.length; i++) {
      _sum[i] += values[i];
    }
    _isSettled = false;
  }

  var _isSettled = false;

  void _settle() {
    if (_isSettled) return;
    _isSettled = true;
    double middle(double Function(TableCell cell) value) =>
        medianOf([for (final cell in cells) value(cell)]);
    shape = CaptureShape(
      normalized(_sum),
      middle((cell) => cell.writing.shape.aspect),
    );
    width = middle((cell) => cell.writing.box.width.toDouble());
    height = middle((cell) => cell.writing.box.height.toDouble());
    final tiles = [for (final cell in cells) ?cell.writing.tile];
    tile = tiles.length * 2 < cells.length
        ? null
        : CaptureColor(
            medianOf([for (final tile in tiles) tile.red]),
            medianOf([for (final tile in tiles) tile.green]),
            medianOf([for (final tile in tiles) tile.blue]),
          );
    _tint = middle((cell) => cell.writing.tint);
    final off = sortedBy([
      for (final cell in cells) (cell.writing.tint - _tint).abs(),
    ], (off) => off);
    _tintSpread = off[off.length * 4 ~/ 5];
  }
}

/// A cell of a table that has something in it.
class TableCell {
  TableCell(this.row, this.column, this.writing);

  final int row;
  final int column;
  final TableWriting writing;

  late TableMark mark;

  /// How far it is from what its mark looks like, and the other marks it looks
  /// nearly as much like.
  late double distance;
  late List<TableMark> rivals;

  /// Whether it is only like the others that have its mark.
  bool isUnsure = false;
}

/// Tells which cells of a table have the same mark. A whole ward writes them
/// alike, so there are enough of each to know a blurred one by.
class TableMarks {
  const TableMarks._(this.marks);

  /// The most common first.
  final List<TableMark> marks;

  factory TableMarks.of(List<TableCell> cells) {
    if (cells.isEmpty) return const TableMarks._([]);
    final usual = medianOf([
      for (final cell in cells) cell.writing.box.height.toDouble(),
    ]);
    return _MarkSorter(cells, usual).sort();
  }
}

class _MarkSorter {
  _MarkSorter(this.cells, this.usualHeight);

  final List<TableCell> cells;

  /// How high most writing is.
  final double usualHeight;

  TableMarks sort() {
    var marks = <TableMark>[];
    for (final cell in cells) {
      final nearest = _nearest(cell, marks);
      if (nearest != null && nearest.$2 < 1) {
        nearest.$1
          .._add(cell)
          .._settle();
      } else {
        marks.add(
          TableMark._()
            .._add(cell)
            .._settle(),
        );
      }
    }
    for (var round = 0; round < 3; round++) {
      marks = _merged(_again(marks));
    }
    marks = _again([for (final mark in marks) ..._split(mark)]);
    marks = _parted(marks);

    // One of its own that is nearly like a common one is asked about.
    for (final mark in [...marks]) {
      if (mark.cells.length > 1) continue;
      final cell = mark.cells.single;
      final nearest = _nearest(
        cell,
        marks.where((other) => other.cells.length > 1),
      );
      if (nearest == null || nearest.$2 >= 1.75) continue;
      cell.isUnsure = true;
      nearest.$1._add(cell);
      marks.remove(mark);
    }
    for (final mark in marks) {
      mark
        .._settle()
        ..isRare = mark.cells.length <= _rare;
    }
    final common = [
      for (final mark in marks)
        if (!mark.isRare) mark,
    ];
    for (final mark in marks) {
      for (final cell in mark.cells) {
        double apart(TableMark mark) =>
            1 - cell.writing.shape.likeness(mark.shape);
        cell
          ..mark = mark
          ..distance = apart(mark);
        cell.rivals = [
          for (final other in common)
            if (other != mark && apart(other) * _clearly < cell.distance) other,
        ];
        // What is left of a letter under a pen looks like another one, and like
        // what is left of the next.
        final isAsPrinted = cell.writing.isCrossed
            ? mark.cells.length > _rare && _distance(cell, mark) < .5
            : _distance(cell, mark) < 1.15;
        if (!isAsPrinted || _isTouched(cell, mark)) cell.isUnsure = true;
      }
      // Another letter that is there once or twice hides among those that look
      // a little like it.
      if (mark.cells.length <= _rare * 3) {
        mark
          ..isLarge =
              mark.width > _widest * 1.5 || mark.height > _tallest * 1.32 + 1
          ..isSmall = mark.height < _lowest * .8;
      }
      final usual = medianOf([for (final cell in mark.cells) cell.distance]);
      for (final cell in mark.cells) {
        // The colour of its tile speaks for one as well.
        final least = cell.writing.tile == null ? .025 : .07;
        if (cell.distance > math.max(least, usual * 5)) cell.isUnsure = true;
      }
    }
    return TableMarks._(sortedBy(marks, (mark) => -mark.cells.length));
  }

  /// How few cells have a mark that may be nothing but chance.
  late final int _rare = math.max(3, cells.length ~/ 100);

  /// How much nearer a cell has to be to its own mark than to another one.
  static const _clearly = .4;

  /// How low, how high and how wide the writing of most cells gets.
  late double _lowest;
  late double _tallest;
  late double _widest;

  /// How far the writing of each row is from the colour it has in the others.
  /// A row that somebody highlighted is another one from end to end.
  late Map<int, double> _shifts;

  /// Whether a pen went over [cell], which is said to have [mark]: it is larger
  /// then than what is printed, or in two colours.
  bool _isTouched(TableCell cell, TableMark mark) {
    if (cell.writing.isRinged) return true;
    final CaptureBox(:width, :height) = cell.writing.box;
    // A longer word is wider, but no higher.
    final high = width > _widest * 1.5 ? 1.2 : 1.32;
    if (height > _tallest * high + 1) return true;
    // Days off somebody asked for are often printed in another colour, and that
    // from end to end.
    if (cell.writing.tint > .85 && _distance(cell, mark) < .5) return false;
    final shift = cell.writing.tint - mark._tint;
    final most = math.max(.35, mark._tintSpread * 2);
    return shift.abs() > most && (shift - _shifts[cell.row]!).abs() > most;
  }

  /// What a pen went over is alike because of the pen, not of what is under
  /// it. So a rare mark is one only if its cells are very much alike.
  List<TableMark> _parted(List<TableMark> marks) {
    final common = sortedBy(marks, (mark) => -mark.cells.length);
    _lowest = double.infinity;
    _tallest = _widest = 0;
    var count = 0;
    for (final mark in common) {
      if (count > cells.length * .7) break;
      _lowest = math.min(_lowest, mark.height);
      _tallest = math.max(_tallest, mark.height);
      _widest = math.max(_widest, mark.width);
      count += mark.cells.length;
    }
    final shifts = <int, List<double>>{};
    for (final mark in marks) {
      for (final cell in mark.cells) {
        (shifts[cell.row] ??= []).add(cell.writing.tint - mark._tint);
      }
    }
    _shifts = shifts.map((row, shifts) => MapEntry(row, medianOf(shifts)));

    return [
      for (final mark in marks)
        if (mark.cells.length > _rare ||
            mark.cells.every(
              (cell) => !_isTouched(cell, mark) && _distance(cell, mark) < .3,
            ))
          mark
        else
          for (final cell in mark.cells)
            TableMark._()
              .._add(cell)
              .._settle(),
    ];
  }

  /// Puts every cell to the one of [marks] it is most like.
  List<TableMark> _again(List<TableMark> marks) {
    final next = {for (final mark in marks) mark: TableMark._()};
    for (final cell in cells) {
      next[_nearest(cell, marks)!.$1]!._add(cell);
    }
    return [
      for (final mark in next.values)
        if (mark.cells.isNotEmpty) mark.._settle(),
    ];
  }

  List<TableMark> _merged(List<TableMark> marks) {
    final sorted = sortedBy(marks, (mark) => -mark.cells.length);
    for (var i = 0; i < sorted.length; i++) {
      for (var j = sorted.length - 1; j > i; j--) {
        final (one, other) = (sorted[i], sorted[j]);
        final apart = _apart(
          one.shape,
          one.width,
          one.height,
          one.tile,
          other.shape,
          other.width,
          other.height,
          other.tile,
        );
        if (apart >= .5) continue;
        other.cells.forEach(one._add);
        one._settle();
        sorted.removeAt(j);
      }
    }
    return sorted;
  }

  /// Letters as alike as D and O fall together at first. Where a mark is made
  /// of two halves that are each much more alike than the two are, it is two.
  List<TableMark> _split(TableMark mark) {
    if (mark.cells.length < 6) return [mark];
    double apart(TableCell cell, CaptureShape shape) =>
        1 - cell.writing.shape.likeness(shape);

    // The furthest ones may be smudged, so it begins from some others as well.
    final least = math.max(2, mark.cells.length ~/ 40);
    final byMean = sortedBy(mark.cells, (cell) => -apart(cell, mark.shape));
    var most = 0.0;
    var best = [mark];
    for (final part in const [.02, .06, .12, .2, .3]) {
      var first = byMean[(byMean.length * part).floor()].writing.shape;
      final byFirst = sortedBy(mark.cells, (cell) => -apart(cell, first));
      var second = byFirst[(byFirst.length * .04).floor()].writing.shape;
      var halves = (TableMark._(), TableMark._());
      for (var round = 0; round < 6; round++) {
        halves = (TableMark._(), TableMark._());
        for (final cell in mark.cells) {
          final isFirst = apart(cell, first) <= apart(cell, second);
          (isFirst ? halves.$1 : halves.$2)._add(cell);
        }
        if (math.min(halves.$1.cells.length, halves.$2.cells.length) < least) {
          break;
        }
        first = (halves.$1.._settle()).shape;
        second = (halves.$2.._settle()).shape;
      }
      if (math.min(halves.$1.cells.length, halves.$2.cells.length) < least) {
        continue;
      }
      final between = 1 - first.likeness(second);
      final within = medianOf([
        for (final cell in halves.$1.cells) apart(cell, first),
        for (final cell in halves.$2.cells) apart(cell, second),
      ]);
      if (between < .012 || between < within * 2.4) continue;
      if (between / within <= most) continue;
      most = between / within;
      best = [halves.$1, halves.$2];
    }
    return best.length == 1 ? best : [for (final half in best) ..._split(half)];
  }

  (TableMark, double)? _nearest(TableCell cell, Iterable<TableMark> marks) {
    (TableMark, double)? best;
    for (final mark in marks) {
      final distance = _distance(cell, mark);
      if (best == null || distance < best.$2) best = (mark, distance);
    }
    return best;
  }

  double _distance(TableCell cell, TableMark mark) => _apart(
    cell.writing.shape,
    cell.writing.box.width.toDouble(),
    cell.writing.box.height.toDouble(),
    cell.writing.tile,
    mark.shape,
    mark.width,
    mark.height,
    mark.tile,
  );

  /// Below 1 for two that may be the same. All are written in one size, so how
  /// large they are tells a dash from a letter.
  double _apart(
    CaptureShape shape,
    double width,
    double height,
    CaptureColor? tile,
    CaptureShape other,
    double otherWidth,
    double otherHeight,
    CaptureColor? otherTile,
  ) {
    // A screen draws the tiles of a duty in one colour, and no photo changes
    // that.
    if (tile != null && otherTile != null) {
      final apart = tile.distanceTo(otherTile) / TableMark.tilesApart;
      if (apart >= 1) return 1 + apart;
    }
    final wide = math.max(width, otherWidth);
    final high = math.max(height, otherHeight);
    final unlike = math.max(
      (width - otherWidth).abs() / (4 + wide * .22),
      (height - otherHeight).abs() / (3 + high * .22),
    );
    // A photo makes letters a little larger or smaller, which says nothing.
    final bySize = math.max(0.0, unlike - .4) / .6;
    if (bySize >= 2) return bySize;
    final byShape = (1 - shape.likeness(other)) / .12;
    // A dash or a dot is too small to have a shape.
    if (high < usualHeight * .45 && wide < usualHeight) {
      return math.max(bySize, byShape * .2);
    }
    return math.max(bySize, byShape);
  }
}
