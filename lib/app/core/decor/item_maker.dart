import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/decor/pixel_look.dart';
import 'package:duty_it/app/core/decor/soft_look.dart';
import 'package:duty_it/app/core/decor/sticker_finish.dart';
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

  /// The thing under [mask] on [photo] made to look like [look], and not
  /// finished yet; null where there is nothing.
  static Pixels? plain(Pixels photo, CutMask mask, OwnLook look) =>
      _plain(photo, mask, look, side: _sides.first);

  /// How large it gets to be looked at by itself.
  static const _portrait = 720;

  /// The same as [finished], but large enough to fill a screen. Null where
  /// there is nothing more to see of it: pixels stay as they are.
  static Pixels? portrait(
    Pixels photo,
    CutMask mask,
    OwnLook look,
    StickerFinish finish,
  ) {
    if (look == OwnLook.pixel) return null;
    final large = _plain(photo, mask, look, side: _portrait);
    return large == null ? null : trim(finish.of(large));
  }

  static Pixels? _plain(
    Pixels photo,
    CutMask mask,
    OwnLook look, {
    required int side,
  }) {
    final cut = switch (look) {
      // Room to grow into.
      OwnLook.soft => mask.cutOut(photo, side: side, margin: side ~/ 12),
      OwnLook.photo => mask.cutOut(photo, side: side, margin: 2),
      OwnLook.pixel => mask.cutOut(
        photo,
        side: PixelLook.cells * PixelLook.cell,
        // For the line around.
        margin: PixelLook.cell * 3 ~/ 2,
      ),
    };
    if (cut == null) return null;
    return trim(switch (look) {
      OwnLook.soft => SoftLook.of(cut),
      OwnLook.photo => cut,
      OwnLook.pixel => PixelLook.of(cut),
    });
  }

  /// A [plain] thing in [look] with its [finish], ready to be kept.
  static MadeItem finished(Pixels plain, OwnLook look, StickerFinish finish) {
    final isDrawn = look == OwnLook.pixel;
    late MadeItem made;
    for (final side in _sides) {
      final small = side == _sides.first || isDrawn
          ? plain
          : _shrunk(plain, side);
      final picture = trim(finish.of(small, isDrawn: isDrawn)) ?? small;
      made = MadeItem(file: WebpWriter.write(picture), shape: shapeOf(picture));
      if (made.file.length <= mostBytes) break;
    }
    return made;
  }

  static Pixels _shrunk(Pixels picture, int side) {
    final parts = Uint8List(picture.width * picture.height);
    for (var i = 0; i < parts.length; i++) {
      parts[i] = picture.bytes[i * 4 + 3];
    }
    final all = CutMask(parts, width: picture.width, height: picture.height);
    return trim(all.cutOut(picture, side: side, margin: 0)!)!;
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
}
