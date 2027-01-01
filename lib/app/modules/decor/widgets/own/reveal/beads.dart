import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_pack.dart';
import 'package:flutter/material.dart';

/// In which order they are on their picture.
enum _Shape { star, heart, pearl, flower, bow }

typedef _Bead = ({
  _Shape shape,
  Color color,
  double size,

  /// Where it comes to rest: from -1 to 1 across and down the place around the
  /// sticker.
  Offset rest,
  double turn,
});

/// Little beads that spill out of a pack together with a sticker, and come to
/// rest around it.
class Beads {
  Beads._(this._shapes);

  final ui.Image _shapes;

  static Future<Beads> open() async => Beads._(await openPackPicture('beads'));

  static const _pink = Color(0xFFFF9FB8);
  static const _butter = Color(0xFFFFD873);
  static const _mint = Color(0xFF9CE5C6);
  static const _sky = Color(0xFF9DCBFF);
  static const _lilac = Color(0xFFCDB4FF);
  static const _pearl = Color(0xFFFFFAF3);

  static const _all = <_Bead>[
    (
      shape: .star,
      color: _butter,
      size: 40,
      rest: Offset(-.80, -.78),
      turn: -.35,
    ),
    (shape: .heart, color: _pink, size: 38, rest: Offset(.78, -.86), turn: .30),
    (shape: .pearl, color: _pearl, size: 17, rest: Offset(-.97, -.34), turn: 0),
    (shape: .flower, color: _sky, size: 33, rest: Offset(.95, -.28), turn: .2),
    (shape: .bow, color: _pink, size: 42, rest: Offset(-.82, .72), turn: -.28),
    (shape: .star, color: _lilac, size: 34, rest: Offset(.86, .62), turn: .42),
    (
      shape: .pearl,
      color: _pearl,
      size: 21,
      rest: Offset(-.30, -1.06),
      turn: 0,
    ),
    (
      shape: .flower,
      color: _pearl,
      size: 27,
      rest: Offset(.27, -1.12),
      turn: -.5,
    ),
    (
      shape: .heart,
      color: _lilac,
      size: 23,
      rest: Offset(-.50, 1.02),
      turn: .4,
    ),
    (shape: .pearl, color: _butter, size: 15, rest: Offset(.42, 1.06), turn: 0),
    (shape: .pearl, color: _pearl, size: 13, rest: Offset(1.02, .18), turn: 0),
    (shape: .star, color: _mint, size: 24, rest: Offset(-1.02, .26), turn: .5),
    (shape: .pearl, color: _pink, size: 14, rest: Offset(-1.02, -.64), turn: 0),
    (
      shape: .heart,
      color: _butter,
      size: 20,
      rest: Offset(.66, .98),
      turn: -.5,
    ),
    (shape: .pearl, color: _pearl, size: 18, rest: Offset(-.98, 1.16), turn: 0),
    (shape: .star, color: _pink, size: 18, rest: Offset(1.04, -.60), turn: .1),
  ];

  /// Draws them [spilt] so far, from 0 to 1, out of [mouth] and around
  /// [field].
  void paint(
    Canvas canvas, {
    required double spilt,
    required Offset mouth,
    required Rect field,
    required double light,
  }) {
    if (spilt <= 0) return;
    final zoom = math.min(1.2, math.max(.72, field.width / 390));
    for (final (index, bead) in _all.indexed) {
      final t = ((spilt - index * .016) / .76).clamp(0.0, 1.0);
      if (t == 0) continue;
      final rest = Offset(
        field.center.dx + bead.rest.dx * (field.width / 2 - 26),
        field.center.dy + bead.rest.dy * field.height / 2,
      );
      final way = Curves.easeOutCubic.transform(t);
      // It is thrown up first, and hops once where it comes down.
      final hop = t < .72
          ? math.sin(t / .72 * math.pi)
          : .13 * math.sin((t - .72) / .28 * math.pi);
      final at = Offset.lerp(mouth, rest, way)! - Offset(0, hop * 92);
      final size = bead.size * zoom * (.35 + .65 * way) * (1 + .22 * hop);
      final shadow = Offset.lerp(mouth, rest, way)! + Offset(0, size * .16);
      canvas
        ..drawOval(
          Rect.fromCenter(
            center: shadow + Offset(size * .05, size * .22),
            width: size * (.78 - .2 * hop),
            height: size * .5,
          ),
          Paint()
            ..color = Color.fromRGBO(
              60,
              40,
              60,
              (.24 * way - .12 * hop).clamp(0, 1),
            )
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * .10),
        )
        ..save()
        ..translate(at.dx, at.dy)
        // The light comes from the same side for all of them, so none is
        // turned far when it lies still.
        ..rotate(bead.turn + (1 - way) * 7 * (index.isEven ? 1 : -1))
        ..drawImageRect(
          _shapes,
          Rect.fromLTWH(bead.shape.index * 128.0, 0, 128, 128),
          Rect.fromCenter(
            center: Offset.zero,
            width: size * 1.25,
            height: size * 1.25,
          ),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..colorFilter = ColorFilter.mode(
              Color.lerp(const Color(0xFF000000), bead.color, light)!,
              BlendMode.modulate,
            ),
        )
        ..restore();
    }
  }

  void dispose() => _shapes.dispose();
}
