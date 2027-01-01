import 'dart:math' as math;

import 'package:flutter/material.dart';

/// What is printed on the packs that new stickers come in. All of it is
/// measured in widths of the pack.
abstract final class PackPrints {
  static const _ink = Color(0xFF2B2A33);

  /// How high the print of a pouch is, and that of the card on a clear bag.
  static const pouchHigh = 1.24;
  static const cardHigh = .25;

  /// The card on top of a clear bag.
  static void card(Canvas canvas, String name) {
    _write(
      canvas,
      name,
      size: .078,
      weight: FontWeight.w800,
      within: const Rect.fromLTWH(.07, .098, .56, .09),
    );
    _write(
      canvas,
      '스티커 1장',
      size: .034,
      weight: FontWeight.w600,
      color: _ink.withValues(alpha: .55),
      within: const Rect.fromLTWH(.07, .182, .56, .05),
    );
    final bars = math.Random(7);
    final bar = Paint()..color = _ink;
    for (var x = .735; x < .925;) {
      final wide = .003 + bars.nextInt(3) * .0028;
      canvas.drawRect(Rect.fromLTWH(x, .122, wide, .088), bar);
      x += wide + .003 + bars.nextInt(3) * .0026;
    }
  }

  /// A label in the middle of a plain pouch.
  static void label(Canvas canvas, String name) {
    const place = Rect.fromLTWH(.25, .565, .50, .17);
    final shape = RRect.fromRectAndRadius(place, const Radius.circular(.045));
    canvas
      ..drawRRect(
        shape.shift(const Offset(0, .006)),
        Paint()
          ..color = const Color(0x55000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .009),
      )
      ..drawRRect(shape, Paint()..color = const Color(0xFFFFFCF7))
      ..drawRRect(
        shape.deflate(.014),
        Paint()
          ..color = const Color(0xFFF2A7B8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .0045,
      );
    _write(
      canvas,
      name,
      size: .062,
      weight: FontWeight.w800,
      within: place.deflate(.03),
      align: TextAlign.center,
    );
  }

  /// Stripes, broad and narrow, a little uneven as on real paper.
  static void stripes(Canvas canvas) {
    _fill(canvas, const Color(0xFFFFF9F0));
    void stripe(double x, double wide, Color color) => canvas.drawRect(
      Rect.fromLTWH(x, 0, wide, pouchHigh),
      Paint()..color = color,
    );
    for (var x = -.03; x < 1; x += .176) {
      stripe(x, .048, const Color(0xFFBFD2E4));
      stripe(x + .066, .030, const Color(0xFFFBE0DF));
      stripe(x + .128, .030, const Color(0xFFFBE0DF));
      for (final line in const [.060, .100, .112, .124, .162]) {
        stripe(x + line, .0032, const Color(0xFFD9BE93));
      }
    }
  }

  static void check(Canvas canvas) {
    _fill(canvas, const Color(0xFFFFFBF7));
    const wide = .0625;
    final half = Paint()..color = const Color(0x80F7A8BC);
    for (var at = 0.0; at < pouchHigh; at += wide * 2) {
      if (at < 1) {
        canvas.drawRect(Rect.fromLTWH(at, 0, wide, pouchHigh), half);
      }
      canvas.drawRect(Rect.fromLTWH(0, at, 1, wide), half);
    }
  }

  /// Nothing but faces of Kong, close together.
  static void kong(Canvas canvas) {
    _fill(canvas, _cream);
    const wide = .25;
    for (var row = -1; row < 7; row++) {
      for (var column = -1; column < 5; column++) {
        canvas
          ..save()
          ..translate(
            (column + (row.isOdd ? .5 : 0)) * wide + .06,
            row * wide * .80 + .05,
          )
          ..rotate(((row * 5 + column * 3) % 7 - 3) * .07)
          ..scale(wide);
        _face(canvas);
        canvas.restore();
      }
    }
  }

  static const _cream = Color(0xFFFBF3E4);

  static void _face(Canvas canvas) {
    const brown = Color(0xFFDDBB8E);
    final line = Paint()
      ..color = brown
      ..style = PaintingStyle.stroke
      ..strokeWidth = .026
      ..strokeCap = StrokeCap.round;
    // Its ears hang down behind its head.
    for (final side in const [-1.0, 1.0]) {
      final ear = Rect.fromCenter(center: Offset.zero, width: .21, height: .42);
      canvas
        ..save()
        ..translate(side * .325, -.02)
        ..rotate(side * -.30)
        ..drawOval(ear, Paint()..color = const Color(0xFFF1D6AE))
        ..drawOval(ear, line)
        ..restore();
    }
    final head = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: .64, height: .56),
      const Radius.elliptical(.30, .27),
    );
    canvas
      ..drawRRect(head, Paint()..color = _cream)
      ..drawRRect(head, line);
    for (final side in const [-1.0, 1.0]) {
      canvas.drawCircle(Offset(side * .12, 0), .026, Paint()..color = brown);
    }
    canvas
      ..drawOval(
        Rect.fromCenter(
          center: const Offset(0, .075),
          width: .075,
          height: .05,
        ),
        Paint()..color = brown,
      )
      ..drawArc(const Rect.fromLTWH(-.08, .07, .08, .08), .2, 2.3, false, line)
      ..drawArc(const Rect.fromLTWH(0, .07, .08, .08), .6, 2.3, false, line);
  }

  static void _fill(Canvas canvas, Color color) => canvas.drawRect(
    const Rect.fromLTWH(0, 0, 1, pouchHigh),
    Paint()..color = color,
  );

  /// Letters are laid out larger than life, as tiny ones would be rounded.
  static const _zoom = 400.0;

  static void _write(
    Canvas canvas,
    String text, {
    required double size,
    required FontWeight weight,
    required Rect within,
    Color color = _ink,
    TextAlign align = TextAlign.start,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: size * _zoom,
          fontWeight: weight,
          letterSpacing: -.02 * size * _zoom,
          color: color,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: 1,
      ellipsis: '…',
    )..layout(minWidth: within.width * _zoom, maxWidth: within.width * _zoom);
    canvas
      ..save()
      ..translate(within.left, within.center.dy - painter.height / _zoom / 2)
      ..scale(1 / _zoom);
    painter.paint(canvas, Offset.zero);
    canvas.restore();
    painter.dispose();
  }
}
