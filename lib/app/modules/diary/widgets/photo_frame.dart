import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// A photo in a soft frame that stands on something.
class PhotoFrame extends StatelessWidget {
  const PhotoFrame(
    this.photo, {
    super.key,
    required this.size,
    required this.isNight,
  });

  final ui.Image photo;
  final double size;

  /// Whether it stands in the light of the night.
  final bool isNight;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _FramePainter(photo, isNight: isNight),
  );
}

/// Drawn on a square of 100.
class _FramePainter extends CustomPainter {
  const _FramePainter(this.photo, {required this.isNight});

  final ui.Image photo;
  final bool isNight;

  static RRect _round(
    double x,
    double y,
    double width,
    double height,
    double r,
  ) => RRect.fromRectAndRadius(
    Rect.fromLTWH(x, y, width, height),
    Radius.circular(r),
  );

  static final _frame = _round(9, 5, 82, 86, 17);
  static final _opening = _round(19, 15, 62, 66, 9);

  @override
  void paint(Canvas canvas, Size size) {
    Paint stroke(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;

    canvas
      ..save()
      ..scale(size.width / 100, size.height / 100);
    _paintShadow(canvas);
    canvas
      ..drawRRect(
        _frame,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isNight
                ? const [Color(0xFF8E8BB4), Color(0xFF4B4A74)]
                : const [AppColors.white, Color(0xFFD9D6EE)],
          ).createShader(_frame.outerRect),
      )
      // Light falls on it from the upper left, and it is in the shade on the
      // other side.
      ..save()
      ..clipRRect(_frame)
      ..drawRRect(
        _round(9.6, 5.8, 87, 92, 17),
        stroke(5, isNight ? const Color(0x57D6D6FF) : const Color(0xF2FFFFFF)),
      )
      ..drawRRect(
        _round(4, -1, 86.4, 91.4, 17),
        stroke(
          5.5,
          isNight ? const Color(0x57141236) : const Color(0x427870B2),
        ),
      )
      ..restore()
      ..save()
      ..clipRRect(_opening);
    _paintPhoto(canvas);
    if (isNight) {
      canvas.drawRRect(_opening, Paint()..color = const Color(0x2914123A));
    }
    // It lies a little deeper than the frame.
    canvas
      ..drawRRect(_round(18, 14, 68, 72, 9), stroke(3, const Color(0x381E1A46)))
      ..restore()
      ..restore();
  }

  void _paintShadow(Canvas canvas) {
    final colors = isNight
        ? const [Color(0x9E040616), Color(0x4D040616), Color(0x00040616)]
        : const [Color(0x66222654), Color(0x2B222654), Color(0x00222654)];
    // A round gradient, pressed flat.
    canvas
      ..save()
      ..translate(50, 91)
      ..scale(44, 44 * .12)
      ..drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = RadialGradient(
            colors: colors,
            stops: const [0, .6, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
      )
      ..restore();
  }

  void _paintPhoto(Canvas canvas) {
    final into = _opening.outerRect;
    final whole = Size(photo.width.toDouble(), photo.height.toDouble());
    final part = applyBoxFit(BoxFit.cover, whole, into.size).source;
    canvas.drawImageRect(
      photo,
      Alignment.center.inscribe(part, Offset.zero & whole),
      into,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) =>
      oldDelegate.photo != photo || oldDelegate.isNight != isNight;
}
