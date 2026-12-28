import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/decor/soft_look.dart';
import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/webp_writer.dart';

/// An item made of a photo, as it is kept and sent.
class MadeItem {
  const MadeItem({required this.file, required this.shape});

  /// The picture as WebP.
  final Uint8List file;
  final DecorShape shape;
}

/// Makes items of things cut out of photos. It takes nothing but the phone:
/// the photo stays where it is, and only the item leaves it.
abstract final class ItemMaker {
  /// How large the pictures get: as large as any on the screen, or smaller
  /// where a photo full of grain would take more room than there is.
  static const _sides = [272, 216, 168];

  /// The most the account takes.
  static const mostBytes = 200 * 1024;

  /// The thing under [mask] on [photo] made to look like [look]; null where
  /// there is nothing.
  static MadeItem? make(Pixels photo, CutMask mask, OwnLook look) {
    MadeItem? made;
    for (final side in _sides) {
      final cut = switch (look) {
        // Room to grow into.
        OwnLook.soft => mask.cutOut(photo, side: side, margin: side ~/ 12),
        OwnLook.photo => mask.cutOut(photo, side: side, margin: 2),
        OwnLook.pixel => mask.cutOut(
          photo,
          side: _cells * _cell,
          margin: 3 * _cell,
        ),
      };
      if (cut == null) return null;
      final picture = trim(switch (look) {
        OwnLook.soft => SoftLook.of(cut),
        OwnLook.photo => cut,
        OwnLook.pixel => _pixelLook(cut),
      });
      if (picture == null) return null;
      made = MadeItem(file: WebpWriter.write(picture), shape: shapeOf(picture));
      if (made.file.length <= mostBytes) break;
    }
    return made;
  }

  /// [picture] without the empty space around it.
  static Pixels? trim(Pixels picture) => switch (picture.bounds) {
    final box? => picture.cut(box),
    null => null,
  };

  /// How large an item is beside the others, and where it stands, as seen from
  /// its [picture]. Any phone makes the same of it, so it is not told.
  static DecorShape shapeOf(Pixels picture) {
    final Pixels(:width, :height, :bytes) = picture;
    // Where its lowest part touches the ground.
    var left = width;
    var right = 0;
    for (
      var y = math.max(0, (height - 1 - height * .07).floor());
      y < height;
      y++
    ) {
      for (var x = 0; x < width; x++) {
        if (bytes[(y * width + x) * 4 + 3] <= 110) continue;
        left = math.min(left, x);
        right = math.max(right, x + 1);
      }
    }
    if (right == 0) (left, right) = (0, width);
    final slope = width / height;
    final (wide, high) = slope >= 1
        ? (_most, _most / slope)
        : (_tall * slope, _tall);
    return DecorShape(
      wide,
      high,
      (left + right) / 2 / width,
      (right - left) / width,
    );
  }

  /// As large as the items of the app are.
  static const _most = 1.8;
  static const _tall = 1.9;

  // ---------- Pixels ----------

  static const _cells = 32;

  /// Pixels of the photo that go into one cell, across and down.
  static const _cell = 8;
  static const _colors = 8;

  /// A drawing of a few large pixels: the mean colour of each, no more than
  /// eight in all, with a dark line around.
  static Pixels _pixelLook(Pixels cut) {
    final cells = List<_Color?>.filled(_cells * _cells, null);
    for (var j = 0; j < _cells; j++) {
      for (var i = 0; i < _cells; i++) {
        var a = 0, r = 0, g = 0, b = 0;
        for (var y = j * _cell; y < (j + 1) * _cell; y++) {
          for (var x = i * _cell; x < (i + 1) * _cell; x++) {
            final at = (y * cut.width + x) * 4;
            final alpha = cut.bytes[at + 3];
            a += alpha;
            r += cut.bytes[at] * alpha;
            g += cut.bytes[at + 1] * alpha;
            b += cut.bytes[at + 2] * alpha;
          }
        }
        if (a < 110 * _cell * _cell) continue;
        cells[j * _cells + i] = (r: r / a, g: g / a, b: b / a);
      }
    }
    final palette = _palette([for (final cell in cells) ?cell]);
    _Color? colorAt(int x, int y) {
      if (x < 0 || y < 0 || x >= _cells || y >= _cells) return null;
      final cell = cells[y * _cells + x];
      return cell == null ? null : palette[_nearest(palette, cell)];
    }

    final out = Pixels.empty(_cells, _cells);
    for (var y = 0, at = 0; y < _cells; y++) {
      for (var x = 0; x < _cells; x++, at += 4) {
        var color = colorAt(x, y);
        if (color == null) {
          final around = [
            ?colorAt(x - 1, y),
            ?colorAt(x + 1, y),
            ?colorAt(x, y - 1),
            ?colorAt(x, y + 1),
          ];
          if (around.isEmpty) continue;
          final mean = _meanOf(around);
          color = (r: mean.r * .5, g: mean.g * .44, b: mean.b * .5);
        }
        out.bytes
          ..[at] = color.r.round()
          ..[at + 1] = color.g.round()
          ..[at + 2] = color.b.round()
          ..[at + 3] = 255;
      }
    }
    return out;
  }

  /// The few colours that come nearest to all of [colors]. They start evenly
  /// from dark to light, so the same photo always gives the same.
  static List<_Color> _palette(List<_Color> colors) {
    if (colors.isEmpty) return const [];
    double light(_Color color) => color.r * .3 + color.g * .59 + color.b * .11;
    final sorted = [...colors]..sort((a, b) => light(a).compareTo(light(b)));
    final count = math.min(_colors, sorted.length);
    var palette = [
      for (var k = 0; k < count; k++)
        sorted[((k + .5) * sorted.length / count).floor()],
    ];
    for (var round = 0; round < 8; round++) {
      final groups = List.generate(count, (_) => <_Color>[]);
      for (final color in colors) {
        groups[_nearest(palette, color)].add(color);
      }
      palette = [
        for (final (k, group) in groups.indexed)
          group.isEmpty ? palette[k] : _meanOf(group),
      ];
    }
    return palette;
  }

  static int _nearest(List<_Color> palette, _Color color) {
    var best = 0;
    var least = double.infinity;
    for (final (k, each) in palette.indexed) {
      final r = color.r - each.r;
      final g = color.g - each.g;
      final b = color.b - each.b;
      final distance = r * r + g * g + b * b;
      if (distance < least) (best, least) = (k, distance);
    }
    return best;
  }

  static _Color _meanOf(List<_Color> colors) {
    var r = 0.0, g = 0.0, b = 0.0;
    for (final color in colors) {
      r += color.r;
      g += color.g;
      b += color.b;
    }
    final n = colors.length;
    return (r: r / n, g: g / n, b: b / n);
  }
}

typedef _Color = ({double r, double g, double b});
