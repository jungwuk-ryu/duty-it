import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/modules/decor/widgets/own/reveal/beads.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/new_sticker.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_pack.dart';
import 'package:flutter/material.dart';

/// When what happens once the pack is torn open, in seconds.
abstract final class OpenTimes {
  static const gape = (.0, .38);
  static const strip = (.0, .75);
  static const rise = (.16, 1.02);
  static const spill = (.96, 2.1);
  static const fall = (.92, 1.62);
  static const fly = (.98, 1.66);
  static const ring = (1.42, 2.05);
  static const shine = (1.55, 2.35);
  static const words = (1.62, 2.1);
  static const end = 2.4;
}

/// What the table looks like, going by the colour of the sticker.
class RevealRoom {
  RevealRoom({required double? hue, required this.isNight})
    : color = switch (isNight) {
        true => const HSLColor.fromAHSL(1, 252, .20, .145).toColor(),
        // Something grey lies on pink.
        false => HSLColor.fromAHSL(1, hue ?? _plain, .72, .925).toColor(),
      };

  static const _plain = 346.0;

  final bool isNight;
  final Color color;

  /// How much light there is.
  double get light => isNight ? .84 : 1;
  Color get ink => isNight ? const Color(0xFFF7F4F8) : const Color(0xFF26232B);

  /// What lies in the dark.
  Color get shade =>
      HSLColor.fromColor(color)
          .withLightness(isNight ? .03 : .30)
          .withSaturation(.35)
          .toColor();
}

/// Where things are on a screen of some size.
class RevealStage {
  RevealStage(Size size, {required this.pack, required NewSticker sticker})
    : field = Rect.fromLTRB(
        0,
        math.min(84, size.height * .10),
        size.width,
        size.height - math.min(236, size.height * .36),
      ),
      wide = math.min(
        math.min(size.width, 520) * .74,
        size.height * .47 / pack.high,
      ),
      _size = size {
    final fitted = applyBoxFit(
      BoxFit.contain,
      sticker.size,
      Size(math.min(size.width, 520) * .70, field.height * .70),
    );
    goal = Alignment.center.inscribe(fitted.destination, field);
  }

  final Size _size;
  final StickerPack pack;

  /// Where there are no words.
  final Rect field;

  /// How wide the pack is.
  final double wide;

  /// Where the sticker ends up.
  late final Rect goal;

  /// The pack as it lies there.
  Rect get lies => Rect.fromCenter(
    center: Offset(_size.width / 2, _size.height * .47),
    width: wide,
    height: wide * pack.high,
  );

  /// How far the sticker has to come up to be out of it, in widths.
  double get out => pack.goods.bottom - pack.tear + .02;
}

/// A pack is laid on the table, torn open, and a sticker comes out of it.
class RevealPainter extends CustomPainter {
  RevealPainter({
    required this.sticker,
    required this.pack,
    required this.beads,
    required this.room,
    required this.isHologram,
    required this.arrival,
    required this.wait,
    required this.tear,
    required this.opening,
    required this.sway,
    required this.tilt,
  }) : super(
         repaint: Listenable.merge([arrival, wait, tear, opening, sway, tilt]),
       );

  final NewSticker sticker;
  final StickerPack pack;
  final Beads beads;
  final RevealRoom room;
  final bool isHologram;

  /// How far the pack has come, from 0 to 1.
  final Animation<double> arrival;

  /// How long it has been waiting to be torn.
  final Animation<double> wait;
  final Animation<double> tear;

  /// What happens afterwards.
  final Animation<double> opening;

  /// It moves a little while it is looked at.
  final Animation<double> sway;
  final ValueNotifier<Offset> tilt;

  double _part((double, double) span, [Curve curve = Curves.linear]) =>
      curve.transform(
        ((opening.value * OpenTimes.end - span.$1) / (span.$2 - span.$1)).clamp(
          0.0,
          1.0,
        ),
      );

  @override
  void paint(Canvas canvas, Size size) {
    final stage = RevealStage(size, pack: pack, sticker: sticker);
    _paintTable(canvas, size, stage);
    final fly = _part(OpenTimes.fly);
    _paintPack(canvas, size, stage, holdsSticker: fly == 0);
    final ring = _part(OpenTimes.ring);
    if (ring > 0 && ring < 1) _paintRing(canvas, stage, ring);
    beads.paint(
      canvas,
      spilt: _part(OpenTimes.spill),
      mouth: stage.lies.topCenter + Offset(0, stage.wide * pack.tear),
      field: stage.field,
      light: room.light,
    );
    if (fly > 0) _paintSticker(canvas, stage, fly);
  }

  void _paintTable(Canvas canvas, Size size, RevealStage stage) {
    final color = room.color;
    final bright = HSLColor.fromColor(color);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          stage.field.center,
          size.longestSide * .72,
          [
            bright
                .withLightness((bright.lightness + .035).clamp(0.0, 1.0))
                .toColor(),
            bright
                .withLightness((bright.lightness - .035).clamp(0.0, 1.0))
                .toColor(),
          ],
        ),
    );
    const step = 26.0;
    canvas.drawPoints(
      ui.PointMode.points,
      [
        for (var y = step / 2; y < size.height; y += step)
          for (var x = (size.width / 2) % step; x < size.width; x += step)
            Offset(x, y),
      ],
      Paint()
        ..color = room.ink.withValues(alpha: room.isNight ? .10 : .09)
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }

  // ---------- The pack ----------

  void _paintPack(
    Canvas canvas,
    Size size,
    RevealStage stage, {
    required bool holdsSticker,
  }) {
    final fall = _part(OpenTimes.fall, Curves.easeInCubic);
    if (fall == 1 || arrival.value == 0) return;
    final wide = stage.wide;
    final came = Curves.easeOutBack.transform(arrival.value);
    final landed = Curves.easeOutCubic.transform(arrival.value);
    final gape = _part(OpenTimes.gape, Curves.easeOutCubic);
    final rise = _part(OpenTimes.rise, Curves.easeInOutCubic);
    final pull = math.sin(rise * math.pi);

    // It gives way a little to being torn, and to what comes out of it.
    final tug = math.sin(tear.value * math.pi);
    final center =
        stage.lies.center +
        Offset(
          3 * tug,
          (1 - came) * -(stage.lies.bottom + 60) +
              rise * wide * .20 +
              fall * (size.height - stage.lies.top),
        );
    final turn =
        .42 * (1 - came) -
        .045 * (1 - gape) +
        .018 * tug +
        .012 * math.sin(rise * 5 * math.pi) * pull +
        .30 * fall;
    final idle = wait.value * 2 * math.pi;
    final calm = math.sin(math.min(1, wait.value) * math.pi);
    final held =
        Offset(
          .10 * math.sin(idle) * calm,
          -.07 * math.sin(idle * 1.5) * calm,
        ) +
        tilt.value * (1 - gape);
    final at = (
      torn: tear.value,
      open: gape * (1 + .25 * pull),
      tilt:
          held * 1.5 +
          Offset(
            (1 - landed) * .9 + .10 * tug,
            (1 - landed) * -.5 - .12 * pull,
          ),
      risen: rise * stage.out,
    );

    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..transform(
        (Matrix4.identity()
              ..setEntry(3, 2, .0011)
              ..rotateX(-held.dy)
              ..rotateY(held.dx)
              ..rotateZ(turn))
            .storage,
      )
      ..translate(-wide / 2, -wide * pack.high / 2);
    _paintShade(canvas, wide, landed);
    void piece(PackPiece piece) => pack.paint(
      canvas,
      piece,
      wide: wide,
      sticker: sticker,
      at: at,
      room: room.color,
      light: room.light,
    );
    if (gape > 0) {
      piece(PackPiece.back);
      if (holdsSticker) {
        final goods = pack.goods.shift(Offset(0, -at.risen));
        final place = Rect.fromLTRB(
          goods.left * wide,
          goods.top * wide,
          goods.right * wide,
          goods.bottom * wide,
        );
        _drawImage(canvas, sticker.front, place, Paint());
      }
    }
    piece(PackPiece.front);
    _paintStrip(canvas, wide, () => piece(PackPiece.strip));
    if (wait.value > 0 && tear.value == 0) _paintWay(canvas, wide);
    canvas.restore();
  }

  void _paintShade(Canvas canvas, double wide, double landed) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        wide * .03,
        wide * (opening.value > 0 ? pack.tear + .05 : .03),
        wide * .94,
        wide * (pack.high - .05 - (opening.value > 0 ? pack.tear + .02 : 0)),
      ),
      Radius.circular(wide * .03),
    );
    for (final (drop, soft, alpha) in const [
      (.018, .018, .30),
      (.075, .070, .26),
    ]) {
      canvas.drawRRect(
        body.shift(Offset(wide * drop * .25, wide * drop * (2 - landed))),
        Paint()
          ..color = room.shade.withValues(
            alpha: alpha * landed * (room.isNight ? 2 : 1),
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, wide * soft),
      );
    }
  }

  /// The strip stays where it is until it is off.
  void _paintStrip(Canvas canvas, double wide, VoidCallback draw) {
    if (tear.value == 0) return;
    final off = _part(OpenTimes.strip);
    if (off == 1) return;
    if (off == 0) return draw();
    final from = Offset(wide * .5, wide * pack.tear * .5);
    final gone = Offset(
      wide * .62 * off,
      wide * (-1.25 * off + 1.15 * off * off),
    );
    final isFading = off > .6;
    if (isFading) {
      canvas.saveLayer(
        null,
        Paint()..color = Color.fromRGBO(0, 0, 0, (1 - off) / .4),
      );
    }
    canvas
      ..save()
      ..translate(from.dx + gone.dx, from.dy + gone.dy)
      ..rotate(1.15 * off)
      ..translate(-from.dx, -from.dy);
    draw();
    canvas.restore();
    if (isFading) canvas.restore();
  }

  /// A light runs along the line where it can be torn.
  void _paintWay(Canvas canvas, double wide) {
    final round = (wait.value * 2.4) % 1;
    if (wait.value * 2.4 > 2) return;
    final t = Curves.easeInOutCubic.transform(round);
    final head = wide * (-.15 + 1.5 * t);
    final y = wide * pack.tear;
    final line = Rect.fromLTWH(0, y - 1.2, wide, 2.4);
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(wide * .035, y - 14, wide * .93, 28));
    for (final (high, alpha) in const [(13.0, .35), (2.4, 1.0)]) {
      canvas.drawRect(
        Rect.fromCenter(center: line.center, width: wide, height: high),
        Paint()
          ..maskFilter = high > 3
              ? const MaskFilter.blur(BlurStyle.normal, 5)
              : null
          ..shader = ui.Gradient.linear(
            Offset(head - wide * .40, y),
            Offset(head, y),
            [
              const Color(0x00FFFFFF),
              Colors.white.withValues(alpha: alpha),
              const Color(0x00FFFFFF),
            ],
            const [0, .86, 1],
          ),
      );
    }
    canvas.restore();
  }

  // ---------- The sticker ----------

  void _paintSticker(Canvas canvas, RevealStage stage, double fly) {
    final wide = stage.wide;
    final goods = pack.goods;
    final from =
        stage.lies.topLeft +
        Offset(goods.center.dx, goods.center.dy - stage.out + .20) * wide;
    final lands = Curves.easeOutBack.transform(fly);
    final center = Offset.lerp(from, stage.goal.center, lands)!;
    final scale = ui.lerpDouble(
      goods.width * wide / stage.goal.width,
      1,
      lands,
    )!;
    final calm = 1 - Curves.easeIn.transform(sway.value);
    final wave = sway.value * 4 * math.pi;
    final turnY =
        .55 * math.sin(fly * math.pi) +
        .16 * math.sin(wave) * calm +
        tilt.value.dx;
    final turnX = .07 * math.sin(wave * .5) * calm - tilt.value.dy;
    final place = Rect.fromCenter(
      center: Offset.zero,
      width: stage.goal.width,
      height: stage.goal.height,
    );

    // It hovers over the table, and its shadow keeps off it where it turns.
    final high = .35 + .65 * lands;
    canvas
      ..save()
      ..translate(center.dx - turnY * 26, center.dy + 20 * high + turnX * 26)
      ..scale(scale * 1.01);
    canvas.drawImageRect(
      sticker.frosted,
      Offset.zero &
          Size(
            sticker.frosted.width.toDouble(),
            sticker.frosted.height.toDouble(),
          ),
      Rect.fromCenter(
        center: Offset.zero,
        width: place.width * NewSticker.spread,
        height: place.height * NewSticker.spread,
      ),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.mode(
          room.shade.withValues(alpha: (room.isNight ? .75 : .36)),
          BlendMode.srcIn,
        ),
    );
    canvas
      ..restore()
      ..save()
      ..translate(center.dx, center.dy)
      ..transform(
        (Matrix4.identity()
              ..setEntry(3, 2, .0011)
              ..rotateX(turnX)
              ..rotateY(turnY)
              ..rotateZ(-.10 * math.sin(fly * math.pi))
              ..scaleByDouble(scale, scale, scale, 1))
            .storage,
      );
    _drawImage(canvas, sticker.front, place, Paint());
    _paintShine(canvas, place, turnY, turnX);
    canvas.restore();
  }

  /// Light that runs over it once, and then wherever it is tilted to.
  void _paintShine(Canvas canvas, Rect place, double turnY, double turnX) {
    final sweep = _part(OpenTimes.shine, Curves.easeInOut);
    final lean = math.sin(turnY) + .6 * math.sin(turnX);
    final isSweeping = sweep > 0 && sweep < 1;
    final at = isSweeping ? -.35 + 1.7 * sweep : .5 + 1.9 * lean;
    final strength = isSweeping
        ? (isHologram ? .5 : .62)
        : sweep * (lean.abs() * 2.6).clamp(0.0, 1.0) * .45;
    if (strength < .01) return;
    const wide = .17;
    final box = place.deflate(1);
    Shader band(List<Color> colors, double reach) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
      stops: [
        for (var i = 0; i < colors.length; i++)
          (at - reach + 2 * reach * i / (colors.length - 1)).clamp(0.0, 1.0),
      ],
    ).createShader(box);
    canvas
      ..saveLayer(box, Paint()..blendMode = BlendMode.plus)
      ..save();
    if (isHologram) {
      canvas.drawRect(
        box,
        Paint()
          ..shader = band([
            const Color(0x00FF5EA8),
            for (final color in const [
              Color(0xFFFF5EA8),
              Color(0xFFFFD45E),
              Color(0xFF5EFFB0),
              Color(0xFF5EC8FF),
              Color(0xFFB05EFF),
            ])
              color.withValues(alpha: .55 * strength),
            const Color(0x00B05EFF),
          ], wide * 2.2),
      );
    }
    canvas
      ..drawRect(
        box,
        Paint()
          ..shader = band([
            const Color(0x00FFFFFF),
            Colors.white.withValues(alpha: strength),
            const Color(0x00FFFFFF),
          ], wide),
      )
      ..restore();
    _drawImage(
      canvas,
      sticker.light,
      place,
      Paint()..blendMode = BlendMode.dstIn,
    );
    canvas.restore();
  }

  void _paintRing(Canvas canvas, RevealStage stage, double ring) {
    final reach =
        stage.goal.longestSide *
        (.42 + .55 * Curves.easeOutCubic.transform(ring));
    canvas.drawCircle(
      stage.goal.center,
      reach,
      Paint()
        ..color = Colors.white.withValues(
          alpha: (1 - ring) * (room.isNight ? .35 : .9),
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 26 * (1 - ring) + 1
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 * (1 - ring) + .5),
    );
  }

  void _drawImage(Canvas canvas, ui.Image image, Rect place, Paint paint) =>
      canvas.drawImageRect(
        image,
        Offset.zero & sticker.size,
        place,
        paint..filterQuality = sticker.quality,
      );

  @override
  bool shouldRepaint(RevealPainter old) =>
      old.pack != pack || old.room.color != room.color;
}
