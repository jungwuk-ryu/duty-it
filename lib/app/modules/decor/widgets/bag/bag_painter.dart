import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/sticker_heap.dart';
import 'package:duty_it/app/modules/decor/widgets/bag/loose_print.dart';
import 'package:flutter/material.dart';

/// The film of a bag, with the light in its folds.
class BagFilm {
  BagFilm(this._shader, this._folds);

  final ui.FragmentShader _shader;
  final ui.Image _folds;

  void _paint(
    Canvas canvas,
    Size size, {
    required Offset held,
    required double foot,
    required bool isNight,
  }) {
    final values = [
      size.width,
      size.height,
      held.dx,
      held.dy,
      foot,
      isNight ? 1.0 : 0.0,
    ];
    for (final (index, value) in values.indexed) {
      _shader.setFloat(index, value);
    }
    _shader.setImageSampler(0, _folds, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, Paint()..shader = _shader);
  }

  void dispose() {
    _shader.dispose();
    _folds.dispose();
  }
}

/// All there is to draw of a bag, as it is right now.
class BagScene {
  /// Null until it is known how large the bag is.
  StickerHeap? heap;

  /// Those that are ready, by what they are of.
  final prints = <String, LoosePrint>{};

  /// Null until it is read, and on a phone that cannot draw it.
  BagFilm? film;
  bool isNight = false;
  Offset held = StickerHeap.upright;

  /// So high nothing is written on it.
  double foot = 0;

  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final (:ground, :pattern) = StickerBag.groundAt(isNight: isNight);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.linear(bounds.topCenter, bounds.bottomCenter, [
          ground,
          pattern,
        ]),
    );
    final dot = Paint()
      ..color = Colors.white.withValues(alpha: isNight ? .05 : .6);
    const step = 15.0;
    for (var y = size.height - step * .6; y > 0; y -= step) {
      for (var x = (size.width % step + step) / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), .9, dot);
      }
    }
    for (final each in heap?.stickers ?? const <FallingSticker>[]) {
      prints[each.id]?.paint(
        canvas,
        each.middle.translate(0, size.height),
        size: each.size,
        turn: each.turn,
        dark: isNight ? .62 : .3,
      );
    }
    // Where something is written the film is milky.
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, size.height - foot),
          Offset(0, size.height - foot * .56),
          [
            ground.withValues(alpha: StickerBag.milk),
            ground.withValues(alpha: StickerBag.milk * .42),
            ground.withValues(alpha: 0),
          ],
          const [0, .45, 1],
        ),
    );
    film?._paint(canvas, size, held: held, foot: foot, isNight: isNight);
  }

  void forgetPrints() {
    for (final print in prints.values) {
      print.dispose();
    }
    prints.clear();
  }
}

/// Draws a bag: anew while something in it moves, and as one picture while
/// nothing does.
class BagPainter extends CustomPainter {
  BagPainter(this.scene, {required this.still, required Listenable changes})
    : super(repaint: changes);

  final BagScene scene;

  /// What was drawn once all lay still, and how large that is.
  final (ui.Image, Size)? Function() still;

  @override
  void paint(Canvas canvas, Size size) {
    if (still() case (final image, final drawn)? when drawn == size) {
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.low,
      );
      return;
    }
    scene.paint(canvas, size);
  }

  @override
  bool shouldRepaint(BagPainter oldDelegate) => oldDelegate.scene != scene;
}
