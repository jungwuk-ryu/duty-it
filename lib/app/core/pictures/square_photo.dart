import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/decor/item_maker.dart';
import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/webp_writer.dart';

/// Makes the small square of a photo that is kept of it.
abstract final class SquarePhoto {
  /// How many pixels it has across beside the day somebody counts down to:
  /// more than its card shows, or fewer where a photo full of grain would take
  /// more room than there is.
  static const forCard = [216, 192, 168];

  /// On a page of the diary, where it is looked at.
  static const forPage = [432, 384, 336, 288, 240, 192, 168];

  /// The middle of [photo] as WebP, with the first of [sides] there is room
  /// for.
  static Uint8List of(Pixels photo, {List<int> sides = forCard}) {
    final edge = math.min(photo.width, photo.height);
    final left = (photo.width - edge) ~/ 2;
    final top = (photo.height - edge) ~/ 2;
    final middle = photo.cut(PixelBox(left, top, left + edge, top + edge));
    final all = CutMask(
      Uint8List(edge * edge)..fillRange(0, edge * edge, 255),
      width: edge,
      height: edge,
    );
    late Uint8List file;
    for (final side in sides) {
      file = WebpWriter.write(
        edge <= side
            ? middle
            : _filled(all.cutOut(middle, side: side, margin: 0)!),
      );
      if (file.length <= ItemMaker.mostBytes) break;
    }
    return file;
  }

  /// What was cut out is see-through along its edge, which this has none of.
  static Pixels _filled(Pixels square) {
    for (var at = 3; at < square.bytes.length; at += 4) {
      square.bytes[at] = 255;
    }
    return square;
  }
}
