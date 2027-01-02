import 'package:flutter/material.dart';

/// The signs for the calendar that no icon font has, in its line.
enum DecorSign { item, tape, eraser }

class DecorIcon extends StatelessWidget {
  const DecorIcon(this.sign, {super.key, this.size, this.color});

  final DecorSign sign;

  /// Like an [Icon], as the theme around it says where it is not said.
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return CustomPaint(
      size: Size.square(size ?? theme.size ?? 24),
      painter: _SignPainter(sign, color ?? theme.color ?? Colors.black),
    );
  }
}

class _SignPainter extends CustomPainter {
  const _SignPainter(this.sign, this.color);

  final DecorSign sign;
  final Color color;

  /// The face of the dog that comes with the items.
  static final _face = Path()
    ..moveTo(7.6, 8.2)
    ..arcToPoint(const Offset(16.4, 8.2), radius: const Radius.circular(6.6))
    ..relativeCubicTo(2.2, -1.6, 4.3, -.9, 4.4, 1.2)
    ..relativeCubicTo(.1, 2.2, -1.2, 4, -3, 4.5)
    ..arcToPoint(const Offset(12, 19.4), radius: const Radius.circular(6.3))
    ..arcToPoint(const Offset(6.2, 13.9), radius: const Radius.circular(6.3))
    ..relativeCubicTo(-1.8, -.5, -3.1, -2.3, -3, -4.5)
    ..relativeCubicTo(.1, -2.1, 2.2, -2.8, 4.4, -1.2)
    ..close()
    ..moveTo(9.7, 12.2)
    ..relativeLineTo(0, .5)
    ..moveTo(14.3, 12.2)
    ..relativeLineTo(0, .5)
    ..moveTo(10.9, 15.4)
    ..relativeCubicTo(.7, .5, 1.5, .5, 2.2, 0);

  static final _strip = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(2.6, 7.6, 18.8, 8.8),
        const Radius.circular(4.4),
      ),
    )
    ..moveTo(8.8, 7.8)
    ..relativeLineTo(-2.6, 8.4)
    ..moveTo(13.3, 7.8)
    ..relativeLineTo(-2.6, 8.4)
    ..moveTo(17.8, 7.8)
    ..relativeLineTo(-2.6, 8.4);

  /// A block on its edge, its sleeve on the upper half, over what it rubbed
  /// out.
  static final _block = Path()
    ..moveTo(13.9, 4.4)
    ..relativeLineTo(5.7, 5.7)
    ..relativeArcToPoint(const Offset(0, 2.8), radius: const Radius.circular(2))
    ..relativeLineTo(-7, 7)
    ..lineTo(8.4, 19.9)
    ..relativeLineTo(-4, -4)
    ..relativeArcToPoint(
      const Offset(0, -2.8),
      radius: const Radius.circular(2),
    )
    ..lineTo(11.1, 4.4)
    ..relativeArcToPoint(const Offset(2.8, 0), radius: const Radius.circular(2))
    ..close()
    ..moveTo(8.2, 8.9)
    ..relativeLineTo(7, 7.1)
    ..moveTo(15.8, 19.9)
    ..relativeLineTo(4.6, 0);

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..save()
    ..scale(size.width / 24, size.height / 24)
    ..drawPath(
      switch (sign) {
        DecorSign.item => _face,
        DecorSign.tape => _strip,
        DecorSign.eraser => _block,
      },
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    )
    ..restore();

  @override
  bool shouldRepaint(_SignPainter oldDelegate) =>
      oldDelegate.sign != sign || oldDelegate.color != color;
}
