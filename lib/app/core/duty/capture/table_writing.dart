import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_patches.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// What is written in a cell of a table.
class TableWriting {
  const TableWriting(
    this.box,
    this.shape,
    this.ink, {
    required this.strength,
    this.tint = 0,
    this.tile,
    this.isRinged = false,
    this.isCrossed = false,
  });

  final CaptureBox box;
  final CaptureShape shape;
  final CaptureColor ink;

  /// How much it differs from what it is on, where it does so most.
  final double strength;

  /// How much of it is in a colour and not in black, up to 1.
  final double tint;

  /// The colour of the tile it stands on, as on a screen. Null for one on
  /// paper.
  final CaptureColor? tile;

  /// Whether somebody drew a ring around it.
  final bool isRinged;

  /// Whether something came into the cell from outside that is more than a line
  /// of the table, and may have taken a part of the writing along.
  final bool isCrossed;

  /// The lines of writing in [cell], from the top. A line of the table that
  /// reaches into it is none, nor are the specks of a photo.
  static List<TableWriting> linesIn(CaptureImage image, CaptureBox cell) {
    final area = _inside(image, cell);
    if (area == null) return const [];
    final lines = <CaptureBox>[];
    for (final part in sortedBy(area.parts, (part) => part.top)) {
      final last = lines.lastOrNull;
      if (last != null && part.top <= last.bottom) {
        lines.last = _around(last, part);
      } else {
        lines.add(part);
      }
    }
    // The bar over a letter, or the dot under it, belongs to it.
    final height = lines.fold(0, (most, line) => math.max(most, line.height));
    for (var i = lines.length - 1; i > 0; i--) {
      if (lines[i].top - lines[i - 1].bottom > height * .28) continue;
      if (math.min(lines[i].height, lines[i - 1].height) > height * .5) {
        continue;
      }
      lines[i - 1] = _around(lines[i - 1], lines.removeAt(i));
    }
    return [
      for (final line in lines)
        _read(image, line, area.ground, strength: area.strength),
    ];
  }

  /// All that is written in [cell], [onTiles] if it is a table on a screen.
  /// Null where it is empty.
  static TableWriting? inCell(
    CaptureImage image,
    CaptureBox cell, {
    bool onTiles = false,
  }) {
    final area = _inside(image, cell, onTiles: onTiles);
    if (area == null) return null;
    return _read(
      image,
      area.parts.reduce(_around),
      area.ground,
      strength: area.strength,
      tile: area.isTile ? area.ground : null,
      isRinged: area.isRinged,
      isCrossed: area.isCrossed,
    );
  }

  /// The same where the edge of a photo may cut off some of [cell]: only what
  /// is [from] one share of its width up [to] another is there. Null where
  /// nobody can tell what was written in it.
  static ({TableWriting? read})? inPart(
    CaptureImage image,
    CaptureBox cell, {
    required double from,
    required double to,
    bool onTiles = false,
  }) {
    if (from < .05 && to > .95) {
      return (read: inCell(image, cell, onTiles: onTiles));
    }
    if (to - from < .6) return null;
    final rest = CaptureBox(
      cell.left + (cell.width * from).ceil(),
      cell.top,
      cell.left + (cell.width * to).floor(),
      cell.bottom,
    );
    final read = inCell(image, rest, onTiles: onTiles);
    if (read == null) return to - from < .85 ? null : (read: null);
    // All of it is there only if it stands in the middle, as in any cell.
    final CaptureBox(:left, :right) = read.box;
    final isWhole =
        !read.isCrossed &&
        left > rest.left + _edge &&
        right < rest.right - _edge &&
        (left + right - cell.left - cell.right).abs() < cell.width * .24;
    return isWhole ? (read: read) : null;
  }

  static TableWriting _read(
    CaptureImage image,
    CaptureBox box,
    CaptureColor ground, {
    required double strength,
    CaptureColor? tile,
    bool isRinged = false,
    bool isCrossed = false,
  }) {
    final PatchWriting(box: own, :shape, :ink) = PatchWriting.on(
      image,
      box,
      ground,
    );
    return TableWriting(
      own,
      shape,
      ink ?? ground,
      strength: strength,
      tint: _tintOf(image, own, ground),
      tile: tile,
      isRinged: isRinged,
      isCrossed: isCrossed,
    );
  }

  /// Black takes as much of every colour from the paper it is on, whether that
  /// is white or not.
  static double _tintOf(
    CaptureImage image,
    CaptureBox box,
    CaptureColor ground,
  ) {
    var strongest = 0.0;
    for (var y = box.top; y < box.bottom; y++) {
      for (var x = box.left; x < box.right; x++) {
        strongest = math.max(strongest, image.contrast(x, y, ground));
      }
    }
    var tinted = 0;
    var all = 0;
    for (var y = box.top; y < box.bottom; y++) {
      for (var x = box.left; x < box.right; x++) {
        if (image.contrast(x, y, ground) < strongest * .5) continue;
        final at = (y * image.width + x) * 4;
        final red = image.bytes[at] / math.max(1, ground.red);
        final green = image.bytes[at + 1] / math.max(1, ground.green);
        final blue = image.bytes[at + 2] / math.max(1, ground.blue);
        final most = math.max(red, math.max(green, blue));
        final least = math.min(red, math.min(green, blue));
        all++;
        if (most - least > (1 - least) * .35) tinted++;
      }
    }
    return all == 0 ? 0 : tinted / all;
  }

  static CaptureBox _around(CaptureBox a, CaptureBox b) => CaptureBox(
    math.min(a.left, b.left),
    math.min(a.top, b.top),
    math.max(a.right, b.right),
    math.max(a.bottom, b.bottom),
  );

  static ({
    List<CaptureBox> parts,
    CaptureColor ground,
    double strength,
    bool isTile,
    bool isRinged,
    bool isCrossed,
  })?
  _inside(CaptureImage image, CaptureBox cell, {bool onTiles = false}) {
    var box = CaptureBox(
      cell.left + _edge,
      cell.top + _edge,
      cell.right - _edge,
      cell.bottom - _edge,
    );
    if (box.width < 8 || box.height < 8) return null;
    final ground = image.commonColor(box).color;
    // One may be hardly darker than the table it is on.
    final tile = onTiles
        ? _tileIn(image, cell, ground, reach: 26) ??
              _tileIn(image, cell, ground, reach: 11)
        : null;
    box = tile ?? box;
    final light = math.max(ground.red, math.max(ground.green, ground.blue));
    final ink = _Ink(image, box, ground);
    // How strong the pen was that went through it, if one did.
    var struck = 0.0;
    // A ring drawn around faint writing hides it at first.
    for (var i = 0; i < 3; i++) {
      final strongest = ink.strongest;
      if (strongest < math.max(8, light * .085)) break;
      final wasStruck = ink.wasStruck;
      final (:parts, :isRinged, :wasCleared) = ink.partsAbove(strongest * .4);
      if (ink.wasStruck && !wasStruck) struck = strongest;
      if (parts.isNotEmpty) {
        return (
          parts: parts,
          ground: ground,
          strength: math.max(strongest, struck),
          isTile: tile != null,
          isRinged: isRinged,
          // Nothing of the table gets onto a tile, only its own edge does.
          isCrossed: tile == null && ink.wasCrossed,
        );
      }
      if (!wasCleared) break;
    }
    // It took all of the writing along.
    if (struck == 0) return null;
    return (
      parts: [box],
      ground: ground,
      strength: struck,
      isTile: false,
      isRinged: false,
      isCrossed: true,
    );
  }

  /// How far the lines of the table reach into its cells.
  static const _edge = 3;

  /// The tile the writing stands on in [cell], without its edges: what is no
  /// further than [reach] from [color]. Null where it has none.
  static CaptureBox? _tileIn(
    CaptureImage image,
    CaptureBox cell,
    CaptureColor color, {
    required double reach,
  }) {
    // Without the lines of the table, which may be in much the same colour.
    final CaptureBox(:left, :top) = cell;
    final w = cell.width - 1;
    final h = cell.height - 1;
    final columns = Int32List(w);
    final rows = Int32List(h);
    for (var y = 1; y < h; y++) {
      for (var x = 1; x < w; x++) {
        if (image.contrast(x + left, y + top, color) > reach) continue;
        columns[x]++;
        rows[y]++;
      }
    }
    final x0 = columns.indexWhere((count) => count > h * .5);
    final x1 = columns.lastIndexWhere((count) => count > h * .5) + 1;
    final y0 = rows.indexWhere((count) => count > w * .5);
    final y1 = rows.lastIndexWhere((count) => count > w * .5) + 1;
    if (x0 < 2 || y0 < 2 || x1 >= w || y1 >= h) return null;
    final (wide, high) = (x1 - x0, y1 - y0);
    if (wide < w * .55 || high < h * .55) return null;
    // Its corners may be round, but its sides are straight.
    final isStraight = [
      columns[x0 + 1] / high,
      columns[x1 - 2] / high,
      rows[y0 + 1] / wide,
      rows[y1 - 2] / wide,
    ].every((share) => share > .7);
    if (!isStraight) return null;
    final edge = math.max(2, math.min(wide, high) ~/ 10);
    return CaptureBox(
      left + x0 + edge,
      top + y0 + edge,
      left + x1 - edge,
      top + y1 - edge,
    );
  }
}

/// How much each pixel of a cell differs from its ground.
class _Ink {
  _Ink(CaptureImage image, this._box, CaptureColor ground)
    : _w = _box.width,
      _h = _box.height,
      _values = Float32List(_box.width * _box.height) {
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        _values[y * _w + x] = image.contrast(
          x + _box.left,
          y + _box.top,
          ground,
        );
      }
    }
  }

  final CaptureBox _box;
  final int _w;
  final int _h;
  final Float32List _values;

  /// Whether something came into the cell from outside that is more than a line
  /// of the table.
  bool wasCrossed = false;

  /// Whether that goes through the middle of it.
  bool wasStruck = false;

  /// Taken over nine pixels each, as the grain of a photo is as strong as faint
  /// writing in one.
  double get strongest {
    var most = 0.0;
    for (var y = 1; y + 1 < _h; y++) {
      for (var x = 1; x + 1 < _w; x++) {
        var sum = 0.0;
        for (var v = y - 1; v <= y + 1; v++) {
          for (var u = x - 1; u <= x + 1; u++) {
            sum += _values[v * _w + u];
          }
        }
        if (sum > most) most = sum;
      }
    }
    return most / 9;
  }

  /// What is written, piece by piece. Clears away what came in from outside: a
  /// line of the table, or a pen's.
  ({List<CaptureBox> parts, bool isRinged, bool wasCleared}) partsAbove(
    double least,
  ) {
    final isSeen = Uint8List(_w * _h);
    final parts = <CaptureBox>[];
    final pieces = <List<int>>[];
    var wasCleared = false;
    for (var start = 0; start < _values.length; start++) {
      if (isSeen[start] != 0 || _values[start] < least) continue;
      var left = _w, top = _h, right = 0, bottom = 0;
      final piece = [start];
      isSeen[start] = 1;
      for (var i = 0; i < piece.length; i++) {
        final x = piece[i] % _w;
        final y = piece[i] ~/ _w;
        left = math.min(left, x);
        right = math.max(right, x + 1);
        top = math.min(top, y);
        bottom = math.max(bottom, y + 1);
        _around(piece[i], 1, (next) {
          if (isSeen[next] != 0 || _values[next] < least) return;
          isSeen[next] = 1;
          piece.add(next);
        });
      }
      if (piece.length < 6) continue;
      // Writing stands in the middle, with room above or below it.
      final isFromOutside =
          (top == 0 || bottom == _h) && bottom - top <= 3 ||
          (left == 0 || right == _w) && right - left <= 3 ||
          top == 0 && bottom == _h ||
          (top == 0 || bottom == _h || left == 0 || right == _w) &&
              (bottom < _h * .3 || top > _h * .7);
      if (isFromOutside) {
        wasCleared = true;
        if (right - left > _deep && bottom - top > _deep) wasCrossed = true;
        if (left < _w * .4 &&
            right > _w * .6 &&
            top < _h * .4 &&
            bottom > _h * .6) {
          wasStruck = true;
        }
        for (final at in piece) {
          _around(at, 2, (near) => _values[near] = 0);
        }
        continue;
      }
      parts.add(
        CaptureBox(
          _box.left + left,
          _box.top + top,
          _box.left + right,
          _box.top + bottom,
        ),
      );
      pieces.add(piece);
    }
    return (
      parts: parts,
      isRinged: _hasRing(parts, pieces),
      wasCleared: wasCleared,
    );
  }

  /// Whether one of [pieces] goes all the way around the others. No letter
  /// does, but a ring somebody drew.
  bool _hasRing(List<CaptureBox> parts, List<List<int>> pieces) {
    if (parts.length < 2) return false;
    final around = parts.reduce(TableWriting._around);
    final outer = parts.indexWhere(
      (part) => part.width == around.width && part.height == around.height,
    );
    if (outer < 0) return false;
    for (final (i, part) in parts.indexed) {
      if (i == outer) continue;
      final x = (part.left + part.right) ~/ 2 - _box.left;
      final y = (part.top + part.bottom) ~/ 2 - _box.top;
      var sides = 0;
      for (final at in pieces[outer]) {
        final (u, v) = (at % _w, at ~/ _w);
        if (v == y) sides |= u < x ? 1 : 2;
        if (u == x) sides |= v < y ? 4 : 8;
      }
      if (sides != 15) return false;
    }
    return true;
  }

  /// How far into the cell a line of the table may reach where the paper is
  /// bent.
  static const _deep = 7;

  void _around(int at, int reach, void Function(int near) use) {
    final x = at % _w;
    final y = at ~/ _w;
    final bottom = math.min(_h - 1, y + reach);
    final right = math.min(_w - 1, x + reach);
    for (var v = math.max(0, y - reach); v <= bottom; v++) {
      for (var u = math.max(0, x - reach); u <= right; u++) {
        use(v * _w + u);
      }
    }
  }
}
