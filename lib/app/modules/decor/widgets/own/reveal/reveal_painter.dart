import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/modules/decor/widgets/own/reveal/new_sticker.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/peel.dart';
import 'package:flutter/material.dart';

/// What happens when, in seconds.
abstract final class RevealTimes {
  static const feed = (.2, 1.1);

  /// How many times the sheet is pulled on.
  static const pulls = 4;
  static const cut = (1.15, 1.75);
  static const peel = (1.8, 3.0);
  static const fly = (2.8, 3.5);
  static const burst = (3.35, 4.6);
  static const end = 4.6;
}

/// A sticker comes out of a printer on its sheet, is cut out by a light, peels
/// off and flies up to whoever made it.
class RevealPainter extends CustomPainter {
  RevealPainter({
    required this.sticker,
    required this.isHologram,
    required this.time,
    required this.sway,
    required this.tilt,
  }) : super(repaint: Listenable.merge([time, sway, tilt]));

  final NewSticker sticker;

  /// Whether the light breaks on it.
  final bool isHologram;

  /// From 0 to 1 for all of it.
  final Animation<double> time;

  /// Goes on after that, from 0 to 1 once.
  final Animation<double> sway;

  /// How far somebody tilts it, across and down.
  final ValueNotifier<Offset> tilt;

  double get _now => time.value * RevealTimes.end;

  double _part((double, double) span, [Curve curve = Curves.linear]) =>
      curve.transform(((_now - span.$1) / (span.$2 - span.$1)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final stage = _Stage(size, sticker.size);
    _paintRoom(canvas, size, stage);
    final fly = _part(RevealTimes.fly, Curves.easeInOutCubic);
    if (fly < 1) _paintPress(canvas, stage, fly);
    if (_now >= RevealTimes.fly.$1) _paintFlight(canvas, stage, fly);
  }

  // ---------- The room ----------

  void _paintRoom(Canvas canvas, Size size, _Stage stage) {
    final lit = _part(RevealTimes.burst, Curves.easeOutCubic);
    final glow = sticker.glow;
    final room = Color.lerp(const Color(0xFF12141D), glow, .10 + .14 * lit)!;
    final at = Alignment(0, stage.goal.dy / size.height * 2 - 1);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: at,
          radius: 1.15,
          colors: [room, const Color(0xFF0B0C12)],
        ).createShader(Offset.zero & size),
    );
    if (lit <= 0) return;

    // Rays that turn slowly behind it.
    final reach = size.longestSide * .62 * (.55 + .45 * lit);
    const rays = 14;
    canvas
      ..save()
      ..translate(stage.goal.dx, stage.goal.dy)
      ..rotate(.35 * lit + .9 * sway.value);
    final ray = Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.radial(
        Offset.zero,
        reach,
        [
          glow.withValues(alpha: .26 * lit),
          glow.withValues(alpha: .08 * lit),
          glow.withValues(alpha: 0),
        ],
        const [0, .5, 1],
      );
    for (var i = 0; i < rays; i++) {
      final wide = i.isEven ? .13 : .07;
      final angle = i * 2 * math.pi / rays;
      canvas.drawPath(
        Path()
          ..lineTo(
            math.cos(angle - wide) * reach,
            math.sin(angle - wide) * reach,
          )
          ..lineTo(
            math.cos(angle + wide) * reach,
            math.sin(angle + wide) * reach,
          )
          ..close(),
        ray,
      );
    }
    canvas.restore();
  }

  // ---------- The printer and its sheet ----------

  /// How far the sheet is out.
  double get _fed {
    final at = _part(RevealTimes.feed) * RevealTimes.pulls;
    final done = at.floorToDouble();
    return (done + Curves.easeInOutCubic.transform(at - done)) /
        RevealTimes.pulls;
  }

  void _paintPress(Canvas canvas, _Stage stage, double fly) {
    final fed = _fed;
    final peeled = _part(RevealTimes.peel, Curves.easeInOutSine);
    final sheet = stage.sheet.shift(
      Offset(0, (fed - 1) * (stage.sheet.height + 4)),
    );
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          -stage.size.width,
          stage.slot,
          stage.size.width * 2,
          stage.size.height * 2,
        ),
      );
    // It drops once the sticker is off.
    canvas
      ..translate(0, fly * fly * stage.size.height * .8)
      ..translate(sheet.center.dx, sheet.center.dy)
      ..rotate(.16 * fly)
      ..translate(-sheet.center.dx, -sheet.center.dy);
    _paintSheet(canvas, stage, sheet, fed);
    final place = stage.placeOn(sheet);
    _paintGap(canvas, place, peeled);
    _paintSticker(canvas, place, peeled);
    _paintCut(canvas, place);
    canvas.restore();
    _paintPrinter(canvas, stage, fed, fly);
  }

  void _paintSheet(Canvas canvas, _Stage stage, Rect sheet, double fed) {
    final shape = RRect.fromRectAndRadius(sheet, const Radius.circular(18));
    canvas
      ..drawRRect(
        shape.shift(const Offset(0, 14)),
        Paint()
          ..color = const Color(0x8C000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      )
      ..drawRRect(
        shape,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF1F4FC), Color(0xFFD6DDF0)],
          ).createShader(sheet),
      )
      ..save()
      ..clipRRect(shape);
    final dot = Paint()..color = const Color(0x1F5A6CA8);
    for (var y = sheet.top + 12; y < sheet.bottom; y += 14) {
      for (var x = sheet.left + 12; x < sheet.right; x += 14) {
        canvas.drawCircle(Offset(x, y), .9, dot);
      }
    }
    canvas
      ..restore()
      ..drawRRect(
        shape.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xB3FFFFFF),
      );
  }

  /// What the sticker leaves behind.
  void _paintGap(Canvas canvas, Rect place, double peeled) {
    if (peeled <= 0) return;
    _drawImage(
      canvas,
      sticker.light,
      place,
      Paint()
        ..colorFilter = const ColorFilter.mode(
          Color(0x2E3A4A80),
          BlendMode.srcIn,
        ),
    );
  }

  void _paintSticker(Canvas canvas, Rect place, double peeled) {
    if (peeled <= 0) {
      _drawImage(canvas, sticker.front, place, Paint());
      return;
    }
    if (_now >= RevealTimes.fly.$1) return;
    _paintPeel(canvas, place, peeled);
  }

  void _paintPeel(Canvas canvas, Rect place, double peeled) {
    final peel = Peel(
      place: place,
      part: peeled,
      curl: 5.6 * (1 - Curves.easeInCubic.transform(peeled)),
    );
    final size = sticker.size;
    Paint inked(ui.Image image) => Paint()
      ..filterQuality = sticker.quality
      ..shader = ui.ImageShader(
        image,
        TileMode.decal,
        TileMode.decal,
        Matrix4.identity().storage,
        filterQuality: sticker.quality,
      );
    if (peel.shade(size) case final shade?) {
      canvas
        ..saveLayer(
          place.inflate(place.longestSide * .6),
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: 7,
              sigmaY: 7,
              tileMode: TileMode.decal,
            )
            ..colorFilter = const ColorFilter.mode(
              Color(0x66101838),
              BlendMode.srcIn,
            ),
        )
        ..drawVertices(shade, BlendMode.modulate, inked(sticker.light))
        ..restore();
    }
    canvas.drawVertices(
      peel.front(size),
      BlendMode.modulate,
      inked(sticker.front),
    );
    if (peel.back(size) case final back?) {
      canvas.drawVertices(back, BlendMode.modulate, inked(sticker.back));
    }
  }

  /// A light runs along the line and leaves it cut.
  void _paintCut(Canvas canvas, Rect place) {
    final cut = _part(RevealTimes.cut, Curves.easeInOutSine);
    final fades = 1 - _part((RevealTimes.cut.$2, RevealTimes.cut.$2 + .25));
    if (cut <= 0 || fades <= 0) return;
    final line = sticker.cut.transform(
      (Matrix4.translationValues(
        place.left,
        place.top,
        0,
      )..scaleByDouble(place.width, place.height, 1, 1)).storage,
    );
    const tail = .30;
    Paint pen(double width, Color color, [double blur = 0]) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..color = color
      ..maskFilter = blur == 0 ? null : MaskFilter.blur(BlurStyle.normal, blur);
    for (final metric in line.computeMetrics()) {
      final length = metric.length;
      final head = length * cut;
      canvas.drawPath(
        metric.extractPath(0, head),
        pen(1.2, const Color(0xFFFFFFFF).withValues(alpha: .7 * fades)),
      );
      for (final (share, width, alpha) in const [
        (1.0, 2.0, .35),
        (.6, 2.6, .6),
        (.25, 3.2, 1.0),
      ]) {
        final trace = metric.extractPath(
          math.max(0, head - length * tail * share),
          head,
        );
        canvas
          ..drawPath(
            trace,
            pen(
              width * 4,
              sticker.glow.withValues(alpha: .55 * alpha * fades),
              7,
            ),
          )
          ..drawPath(
            trace,
            pen(width, Colors.white.withValues(alpha: alpha * fades)),
          );
      }
      if (cut >= 1) continue;
      final tip = metric.getTangentForOffset(head)?.position;
      if (tip == null) continue;
      _glowAt(canvas, tip, 26, Colors.white, .9);
      for (var i = 0; i < 7; i++) {
        final life = (_now * 5 + i / 7) % 1;
        final way = Offset.fromDirection(
          _random(i, (_now * 5 + i / 7).floor()) * 2 * math.pi,
          26 * life,
        );
        canvas.drawCircle(
          tip + way + Offset(0, 10 * life * life),
          1.5 * (1 - life),
          Paint()..color = Colors.white.withValues(alpha: 1 - life),
        );
      }
    }
  }

  void _paintPrinter(Canvas canvas, _Stage stage, double fed, double fly) {
    final isFeeding = fed > 0 && fed < 1;
    // It hums while it prints.
    final hum = isFeeding ? .7 * math.sin(_now * 95) : 0.0;
    final work = _part((.05, .25)) * (1 - _part((1.1, 1.4)));
    final body = Rect.fromLTRB(
      stage.sheet.left - 26,
      stage.slot - 52,
      stage.sheet.right + 26,
      stage.slot + 12,
    ).shift(Offset(hum, -fly * (stage.slot + 90)));
    final shape = RRect.fromRectAndRadius(body, const Radius.circular(20));
    final slit = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        body.left + 18,
        body.bottom - 16,
        body.right - 18,
        body.bottom - 9,
      ),
      const Radius.circular(4),
    );
    if (work > 0 && fed > 0) {
      // The light of the slit falls on what comes out of it.
      final under = Rect.fromLTRB(
        stage.sheet.left,
        body.bottom - 2,
        stage.sheet.right,
        body.bottom + 54,
      );
      canvas.drawRect(
        under,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: .9 * work * math.min(1, fed * 5)),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(under),
      );
    }
    canvas
      ..drawRRect(
        shape.shift(const Offset(0, 10)),
        Paint()
          ..color = const Color(0x99000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
      )
      ..drawRRect(
        shape,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF555B70), Color(0xFF2C303E), Color(0xFF1B1E28)],
            stops: [0, .45, 1],
          ).createShader(body),
      )
      ..drawRRect(
        shape.deflate(.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x80FFFFFF), Color(0x0DFFFFFF)],
          ).createShader(body),
      )
      ..drawRRect(slit, Paint()..color = const Color(0xFF05060A));
    if (work > 0) {
      canvas.drawRRect(
        slit.deflate(1.5),
        Paint()
          ..color = sticker.glow.withValues(alpha: work)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    final lamp = Offset(body.right - 26, body.top + 19);
    final isOn = !isFeeding || (_now * 7).floor().isEven;
    final green = isFeeding ? const Color(0xFFFFC85A) : const Color(0xFF6BF0A4);
    if (isOn) _glowAt(canvas, lamp, 12, green, .8);
    canvas.drawCircle(
      lamp,
      3,
      Paint()..color = isOn ? green : const Color(0xFF4A4E5E),
    );
  }

  // ---------- The sticker on its own ----------

  void _paintFlight(Canvas canvas, _Stage stage, double fly) {
    final from = stage.placeOn(stage.sheet);
    final peeled = _part(RevealTimes.peel, Curves.easeInOutSine);
    if (_now < RevealTimes.fly.$1) return;
    final lands = Curves.easeOutBack.transform(fly);
    final center = Offset.lerp(from.center, stage.goal, lands)!;
    final calm = 1 - Curves.easeIn.transform(sway.value);
    final wave = sway.value * 4 * math.pi;
    final bob = -5 * math.sin(wave) * calm;
    final turnY =
        2 * math.pi * _part(RevealTimes.fly, Curves.easeInOutCubic) +
        .20 * math.sin(wave) * calm +
        tilt.value.dx;
    final turnX = .08 * math.sin(wave * .5) * calm - tilt.value.dy;
    final scale = ui.lerpDouble(1, stage.grows, lands)!;
    final place = Rect.fromCenter(
      center: Offset.zero,
      width: from.width,
      height: from.height,
    );
    final burst = _part(RevealTimes.burst);

    _paintRing(canvas, stage, burst);
    // What it stands over is far below.
    final high = ((fly - .75) / .25).clamp(0.0, 1.0);
    _glowAt(
      canvas,
      center + Offset(0, place.height * .5 * scale + 34),
      place.width * .5 * scale,
      Colors.black,
      .5 * high,
      flat: .22,
    );

    canvas
      ..save()
      ..translate(center.dx, center.dy + bob)
      ..transform(
        (Matrix4.identity()
              ..setEntry(3, 2, .0011)
              ..rotateX(turnX)
              ..rotateY(turnY)
              ..rotateZ(-.05 * math.sin(fly * math.pi))
              ..scaleByDouble(scale, scale, scale, 1))
            .storage,
      );
    final isBack = math.cos(turnY) < 0;
    if (peeled < 1) {
      _paintPeel(canvas, place, peeled);
    } else {
      _drawImage(canvas, isBack ? sticker.back : sticker.front, place, Paint());
    }
    if (!isBack) _paintShine(canvas, place, turnY, turnX);
    canvas.restore();
    _paintSparks(canvas, stage, burst);
  }

  /// Light that runs over it once, and then wherever it is tilted to.
  void _paintShine(Canvas canvas, Rect place, double turnY, double turnX) {
    final sweep = _part((3.4, 4.15), Curves.easeInOut);
    final lean = math.sin(turnY) + .6 * math.sin(turnX);
    final isSweeping = sweep > 0 && sweep < 1;
    final at = isSweeping ? -.35 + 1.7 * sweep : .5 + 1.9 * lean;
    final strength = isSweeping
        ? (isHologram ? .5 : .68)
        : (lean.abs() * 2.6).clamp(0.0, 1.0) * .5;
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

  void _paintRing(Canvas canvas, _Stage stage, double burst) {
    if (burst <= 0 || burst >= .6) return;
    final at = Curves.easeOutCubic.transform(burst / .6);
    canvas.drawCircle(
      stage.goal,
      stage.side * (.45 + .75 * at),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14 * (1 - at) + .5
        ..color = Color.lerp(
          Colors.white,
          sticker.glow,
          at,
        )!.withValues(alpha: .7 * (1 - at)),
    );
    _glowAt(
      canvas,
      stage.goal,
      stage.side * 1.1,
      Colors.white,
      .8 * (1 - at) * (1 - at),
    );
  }

  static const _sparks = 34;

  void _paintSparks(Canvas canvas, _Stage stage, double burst) {
    if (burst <= 0 || burst >= 1) return;
    for (var i = 0; i < _sparks; i++) {
      final starts = .14 * _random(i, 1);
      final life = ((burst - starts) / (.5 + .36 * _random(i, 2))).clamp(
        0.0,
        1.0,
      );
      if (life <= 0 || life >= 1) continue;
      final far = Curves.easeOutCubic.transform(life);
      final way = Offset.fromDirection(
        (i + _random(i, 3)) * 2 * math.pi / _sparks,
        stage.side * (.42 + (.28 + .62 * _random(i, 4)) * far),
      );
      final at = stage.goal + way + Offset(0, 46 * life * life);
      final size =
          (i % 3 == 0 ? 11 : 6) *
          (.6 + .6 * _random(i, 5)) *
          math.sin(math.pi * math.sqrt(life));
      final color = Color.lerp(
        Colors.white,
        sticker.glow,
        i.isEven ? .15 : .65,
      )!;
      canvas.drawPath(_star(at, size), Paint()..color = color);
      if (i % 3 == 0) _glowAt(canvas, at, size * 1.8, color, .35);
    }
  }

  // ---------- Parts ----------

  void _drawImage(Canvas canvas, ui.Image image, Rect place, Paint paint) =>
      canvas.drawImageRect(
        image,
        Offset.zero & sticker.size,
        place,
        paint..filterQuality = sticker.quality,
      );

  static Path _star(Offset at, double size) {
    final path = Path()..moveTo(at.dx, at.dy - size);
    for (var i = 1; i <= 4; i++) {
      final to = at + Offset.fromDirection(math.pi / 2 * (i - 1), size);
      path.quadraticBezierTo(at.dx, at.dy, to.dx, to.dy);
    }
    return path..close();
  }

  static void _glowAt(
    Canvas canvas,
    Offset at,
    double reach,
    Color color,
    double alpha, {
    double flat = 1,
  }) {
    if (alpha <= 0 || reach <= 0) return;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(reach, reach * flat)
      ..drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            1,
            [
              color.withValues(alpha: alpha),
              color.withValues(alpha: alpha * .35),
              color.withValues(alpha: 0),
            ],
            const [0, .4, 1],
          ),
      )
      ..restore();
  }

  static double _random(int a, int b) {
    final x = math.sin(a * 127.1 + b * 311.7) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  bool shouldRepaint(RevealPainter oldDelegate) =>
      oldDelegate.sticker != sticker || oldDelegate.isHologram != isHologram;
}

/// Where everything is on a screen of [size].
class _Stage {
  _Stage(this.size, Size picture)
    : side = math.min(300, math.min(size.width * .58, size.height * .34)) {
    final scale = side / picture.longestSide;
    _own = picture * scale;
  }

  final Size size;

  /// The longest side of the sticker on its sheet.
  final double side;
  late final Size _own;

  /// Where the printer lets the sheet out.
  late final double slot = size.height * .5 - side * .86;

  late final Rect sheet = Rect.fromLTWH(
    size.width / 2 - side * .68,
    slot - 10,
    side * 1.36,
    side * 1.5,
  );

  Rect placeOn(Rect sheet) => Rect.fromCenter(
    center: sheet.center + const Offset(0, 5),
    width: _own.width,
    height: _own.height,
  );

  /// Where the sticker ends up, and how much larger.
  Offset get goal => Offset(size.width / 2, size.height * .42);
  double get grows => 1.24;
}
