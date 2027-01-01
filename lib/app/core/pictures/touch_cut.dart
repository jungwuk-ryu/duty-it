import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/small_photo.dart';

/// An oval on a small photo.
typedef _Ring = ({double x, double y, double wide, double high});

/// What may be the thing: how many pixels it has, how clear its edge is, and
/// how much of the way around the photo it takes up.
typedef _Found = ({Uint8List isIn, int size, double clear, double atRim});

/// Finds the thing somebody touched on a photo, on a phone that does not find
/// things by itself.
///
/// How large it is nobody said. So it is looked for in rings of several sizes
/// around the finger, each of which grows with what it finds, and in all of the
/// photo. What has the clearest edge is a thing, and the largest of those is
/// most likely the one that is meant, rather than a part of it.
abstract final class TouchCut {
  /// How small the photo gets to look for the thing, and to follow its edge.
  static const _side = 160;
  static const _fineSide = 256;

  /// The rings, as parts of the shorter side.
  static const _rings = [.12, .2, .3, .42];

  /// The rings around what is chosen already, as parts of that.
  static const _widerRings = [1.35, 1.9, 2.8];

  /// How clear an edge has to be, and how much less clear than the clearest.
  static const _clear = .5;
  static const _behind = .12;

  /// What takes up more of the way around the photo is its ground. What takes
  /// up some of it may be, and needs an edge that is clearer by this much for
  /// all of the way.
  static const _mostAtRim = .5;
  static const _rimCosts = .35;

  /// The same where nothing better is found: some things fill the photo.
  static const _unclear = .35;
  static const _mostAtRimAtAll = .9;

  /// Less of the photo than this is a speck.
  static const _least = .003;

  /// How much larger it has to be to be something else.
  static const _wider = 1.15;

  /// The thing at [x] and [y], in pixels of [photo]. Where that is [chosen]
  /// already it is the next larger one. Null where there is none.
  static CutMask? at(Pixels photo, double x, double y, {CutMask? chosen}) {
    final Pixels(:width, :height) = photo;
    final small = SmallPhoto.of(
      photo,
      PixelBox(0, 0, width, height),
      math.min(_side, math.max(width, height)),
    );
    final across = (x * small.width / width).floor().clamp(0, small.width - 1);
    final down = (y * small.height / height).floor().clamp(0, small.height - 1);
    final at = down * small.width + across;
    final before = chosen == null ? null : small.under(chosen);
    final isWider = before != null && before[at] == 1;

    final found = <_Found>[];
    void look(Uint8List core, _Ring? ring) {
      final isIn = small.tidied(_lookIn(small, core, ring));
      final size = _sizeOf(isIn);
      if (size < small.count * _least) return;
      final (:clear, :atRim) = small.edgeOf(isIn);
      found.add((isIn: isIn, size: size, clear: clear, atRim: atRim));
    }

    if (isWider) {
      final box = PixelBox.around(
        small.width,
        small.height,
        (i) => before[i] == 1,
      )!;
      for (final part in _widerRings) {
        look(before, _ringAround(box, part));
      }
      look(before, null);
    } else {
      // What is under the finger is the thing.
      final core = Uint8List(small.count);
      for (var v = down - 2; v <= down + 2; v++) {
        for (var u = across - 2; u <= across + 2; u++) {
          if (u < 0 || v < 0 || u >= small.width || v >= small.height) continue;
          core[v * small.width + u] = 1;
        }
      }
      final short = math.min(small.width, small.height);
      for (final part in _rings) {
        look(core, (
          x: across.toDouble(),
          y: down.toDouble(),
          wide: part * short,
          high: part * short,
        ));
      }
      look(core, null);
    }

    List<_Found> among({required double clear, required double atRim}) {
      final had = isWider ? _sizeOf(before) * _wider : 0;
      return [
        for (final each in found)
          if (each.size > had && each.clear >= clear && each.atRim <= atRim)
            each,
      ]..sort((a, b) => a.size.compareTo(b.size));
    }

    var things = among(clear: _clear, atRim: _mostAtRim);
    if (things.isEmpty) {
      things = among(clear: _unclear, atRim: _mostAtRimAtAll);
    }
    if (things.isEmpty) return null;
    if (isWider) return _refined(photo, small, things.first.isIn);
    double worth(_Found thing) => thing.clear - thing.atRim * _rimCosts;
    final most = things.map(worth).reduce(math.max);
    return _refined(
      photo,
      small,
      things.lastWhere((thing) => worth(thing) >= most - _behind).isIn,
    );
  }

  static int _sizeOf(Uint8List isIn) => isIn.fold(0, (sum, each) => sum + each);

  static _Ring _ringAround(PixelBox box, double part) => (
    x: (box.left + box.right - 1) / 2,
    y: (box.top + box.bottom - 1) / 2,
    wide: math.max(5, box.width / 2 * part),
    high: math.max(5, box.height / 2 * part),
  );

  static const _rounds = 4;
  static const _growths = 5;

  /// The pixels that hang together with [core], and do not look like what is
  /// outside of [ring], or along the edges of the photo where there is none.
  static Uint8List _lookIn(SmallPhoto small, Uint8List core, _Ring? ring) {
    final SmallPhoto(:width, :height, :count) = small;
    for (var growth = 0; ; growth++) {
      final rim = (math.min(width, height) * .04).ceil();
      var isIn = Uint8List.fromList(core);
      final known = Uint8List(count);
      for (var v = 0, i = 0; v < height; v++) {
        for (var u = 0; u < width; u++, i++) {
          final bool isInside;
          if (ring == null) {
            isInside =
                u >= rim && v >= rim && u < width - rim && v < height - rim;
            known[i] = Known.nothing;
          } else {
            final a = (u - ring.x) / ring.wide, b = (v - ring.y) / ring.high;
            final far = a * a + b * b;
            isInside = far <= 1;
            // It may be larger than the ring, but not by much at once.
            known[i] = far <= 2.2 ? Known.nothing : Known.out;
          }
          if (isInside) isIn[i] = 1;
          if (core[i] == 1) known[i] = Known.isIn;
        }
      }
      for (var round = 0; round < _rounds; round++) {
        final next = _around(small, small.part(isIn, known), core);
        var changes = 0;
        for (var i = 0; i < count; i++) {
          if (next[i] != isIn[i]) changes++;
        }
        isIn = next;
        if (changes < count / 1000) break;
      }
      if (ring == null || growth == _growths) return isIn;

      // Where it goes on beyond what was looked at, more is.
      var edge = 0, cutOff = 0;
      for (var i = 0; i < count; i++) {
        if (isIn[i] == 0) continue;
        final u = i % width;
        for (final j in [
          if (u > 0) i - 1,
          if (u < width - 1) i + 1,
          if (i >= width) i - width,
          if (i < count - width) i + width,
        ]) {
          if (isIn[j] == 1) continue;
          edge++;
          if (known[j] == Known.out) cutOff++;
        }
      }
      if (cutOff <= edge * .03) return isIn;
      ring = _ringAround(
        PixelBox.around(width, height, (i) => isIn[i] == 1)!,
        1.42,
      );
    }
  }

  /// The pixels of [isIn] that hang together with [core].
  static Uint8List _around(SmallPhoto small, Uint8List isIn, Uint8List core) {
    final width = small.width;
    final out = Uint8List.fromList(core);
    final piece = [
      for (var i = 0; i < core.length; i++)
        if (core[i] == 1) i,
    ];
    void add(int i) {
      if (isIn[i] == 0 || out[i] == 1) return;
      out[i] = 1;
      piece.add(i);
    }

    for (var next = 0; next < piece.length; next++) {
      final i = piece[next];
      final u = i % width;
      if (u > 0) add(i - 1);
      if (u < width - 1) add(i + 1);
      if (i >= width) add(i - width);
      if (i < isIn.length - width) add(i + width);
    }
    return out;
  }

  /// [isIn] on the photo, with its edge where it is on that.
  static CutMask _refined(Pixels photo, SmallPhoto small, Uint8List isIn) {
    final Pixels(:width, :height) = photo;
    final rough = CutMask(
      small.enlarged(isIn, photo),
      width: width,
      height: height,
    );
    final box = rough.bounds!;
    final room = math.max(8, math.max(box.width, box.height) * 8 ~/ 100);
    final close = SmallPhoto.of(
      photo,
      PixelBox(
        math.max(0, box.left - room),
        math.max(0, box.top - room),
        math.min(width, box.right + room),
        math.min(height, box.bottom + room),
      ),
      _fineSide,
    );
    final start = close.under(rough);
    // Only near the edge is there a question.
    final reach = math.max(3, math.max(close.width, close.height) ~/ 32);
    final known = Uint8List(close.count);
    final outside = _spread(start, 1, close.width, reach);
    final inside = _spread(start, 0, close.width, reach);
    for (var i = 0; i < close.count; i++) {
      known[i] = start[i] == 1
          ? (inside[i] == 1 ? Known.nothing : Known.isIn)
          : (outside[i] == 1 ? Known.nothing : Known.out);
    }
    final parts = close.enlarged(close.tidied(close.part(start, known)), photo);
    final mask = CutMask(parts, width: width, height: height);
    return mask.size < rough.size ~/ 2 ? rough : mask;
  }

  /// 1 for the pixels that are [value] in [isIn], and those no more than
  /// [steps] away from them.
  static Uint8List _spread(Uint8List isIn, int value, int width, int steps) {
    final out = Uint8List(isIn.length);
    var last = <int>[];
    for (var i = 0; i < isIn.length; i++) {
      if (isIn[i] != value) continue;
      out[i] = 1;
      last.add(i);
    }
    for (var step = 0; step < steps; step++) {
      final next = <int>[];
      void add(int i) {
        if (out[i] == 1) return;
        out[i] = 1;
        next.add(i);
      }

      for (final i in last) {
        final u = i % width;
        if (u > 0) add(i - 1);
        if (u < width - 1) add(i + 1);
        if (i >= width) add(i - width);
        if (i < isIn.length - width) add(i + width);
      }
      last = next;
    }
    return out;
  }
}
