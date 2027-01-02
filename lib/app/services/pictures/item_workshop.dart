import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/pictures/square_photo.dart';
import 'package:duty_it/app/core/decor/item_maker.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/decor/sticker_finish.dart';
import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/outline_cut.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/solid_image.dart';
import 'package:duty_it/app/core/pictures/thing_choice.dart';
import 'package:duty_it/app/core/pictures/touch_cut.dart';
import 'package:flutter/foundation.dart';

/// A photo as the phone works with it, and as it is shown.
typedef OpenPhoto = ({Pixels pixels, ui.Image image});

/// A line around something on a photo, with its places in pixels of that.
typedef Outline = List<(double x, double y)>;

/// Makes items of photos, and leaves the screen free while it does. The photo
/// is worked on here and sent nowhere.
class ItemWorkshop {
  const ItemWorkshop();

  /// How large a photo gets, across or down. More would not be seen on an
  /// item.
  static const _largest = 1024;

  /// Opens [encoded], a photo as it was saved. Throws where it is none.
  Future<OpenPhoto> open(Uint8List encoded) async {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(encoded),
      getTargetSize: (width, height) => width <= _largest && height <= _largest
          ? const ui.TargetImageSize()
          : width > height
          ? const ui.TargetImageSize(width: _largest)
          : const ui.TargetImageSize(height: _largest),
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final data = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    final pixels = Pixels(
      data!.buffer.asUint8List(),
      width: image.width,
      height: image.height,
    );
    _putOnWhite(pixels);
    return (pixels: pixels, image: image);
  }

  /// Behind a picture without a ground, such as a sticker, there is paper.
  static void _putOnWhite(Pixels pixels) {
    final bytes = pixels.bytes;
    for (var at = 0; at < bytes.length; at += 4) {
      final part = bytes[at + 3];
      if (part == 255) continue;
      for (var i = at; i < at + 3; i++) {
        bytes[i] = 255 - (255 - bytes[i]) * part ~/ 255;
      }
      bytes[at + 3] = 255;
    }
  }

  /// What is inside of [line]. Null where that is next to nothing.
  Future<MarkedPart?> outline(Pixels photo, Outline line) => compute(
    (line) => switch (OutlineCut.drawn(
      line,
      width: photo.width,
      height: photo.height,
    )) {
      final all? => MarkedPart(
        all: all,
        thing: OutlineCut.snapped(photo, line),
      ),
      null => null,
    },
    line,
    debugLabel: 'outline',
  );

  /// The thing at [x] and [y], or what goes on around it where that is
  /// [chosen] already. Null where none stands out.
  Future<MarkedPart?> touch(
    Pixels photo,
    double x,
    double y, {
    CutMask? chosen,
  }) => compute(
    (chosen) => switch (TouchCut.at(photo, x, y, chosen: chosen)) {
      final thing? => MarkedPart(all: thing),
      null => null,
    },
    chosen,
    debugLabel: 'touch',
  );

  /// The thing in [look], before it is finished. Null where nothing is left
  /// of it.
  Future<Pixels?> make(Pixels photo, CutMask mask, OwnLook look) => compute(
    (look) => ItemMaker.plain(photo, mask, look),
    look,
    debugLabel: 'item',
  );

  Future<MadeItem> finish(Pixels plain, OwnLook look, StickerFinish finish) =>
      compute(
        (finish) => ItemMaker.finished(plain, look, finish),
        finish,
        debugLabel: 'finish',
      );

  /// The finished item, large enough to fill a screen. Null where the item
  /// itself does.
  Future<ui.Image?> portrait(
    Pixels photo,
    CutMask mask,
    OwnLook look,
    StickerFinish finish,
  ) async {
    final large = await compute(
      (finish) => switch (ItemMaker.portrait(photo, mask, look, finish)) {
        final large? => (large..mixIn()),
        null => null,
      },
      finish,
      debugLabel: 'portrait',
    );
    return large == null
        ? null
        : imageOfPixels(large.bytes, large.width, large.height);
  }

  /// The small square of it that goes beside a D-day.
  Future<Uint8List> square(Pixels photo, {required List<int> sides}) => compute(
    (photo) => SquarePhoto.of(photo, sides: sides),
    photo,
    debugLabel: 'square',
  );

  /// White wherever [mask] is, and see-through elsewhere, to draw with.
  Future<ui.Image> stencil(CutMask mask) {
    final CutMask(:parts, :width, :height) = mask;
    // A see-through pixel holds only as much of its colour as can be seen.
    final pixels = Uint32List(parts.length);
    for (var i = 0; i < parts.length; i++) {
      pixels[i] = parts[i] * 0x01010101;
    }
    return imageOfPixels(pixels.buffer.asUint8List(), width, height);
  }
}
