import 'package:flutter/material.dart';

/// A sign drawn with one even line, which turns bolder for what is chosen.
class LineIcon extends StatelessWidget {
  const LineIcon(
    this.path, {
    super.key,
    this.size = extent,
    this.width = 1.8,
    this.color,
    this.isFilled = false,
  });

  /// The side of the square a [path] is laid out in.
  static const extent = 24.0;

  final Path path;
  final double size;

  /// Of the line, in the square of the [path].
  final double width;

  /// As the theme around it says where it is not said.
  final Color? color;

  /// Whether what the line goes around has its color as well.
  final bool isFilled;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _LinePainter(
      path,
      color ?? IconTheme.of(context).color ?? Colors.black,
      width,
      isFilled: isFilled,
    ),
  );
}

class _LinePainter extends CustomPainter {
  const _LinePainter(
    this.path,
    this.color,
    this.width, {
    required this.isFilled,
  });

  final Path path;
  final Color color;
  final double width;
  final bool isFilled;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / LineIcon.extent);
    if (isFilled) canvas.drawPath(path, Paint()..color = color);
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.path != path ||
      old.color != color ||
      old.width != width ||
      old.isFilled != isFilled;
}

abstract final class LineIcons {
  static final paper = Path()
    ..moveTo(7, 3.5)
    ..relativeLineTo(7.2, 0)
    ..lineTo(19, 8.3)
    ..lineTo(19, 19)
    ..arcToPoint(const Offset(17.5, 20.5), radius: const Radius.circular(1.5))
    ..lineTo(7, 20.5)
    ..arcToPoint(const Offset(5.5, 19), radius: const Radius.circular(1.5))
    ..lineTo(5.5, 5)
    ..arcToPoint(const Offset(7, 3.5), radius: const Radius.circular(1.5))
    ..close()
    ..moveTo(14, 3.7)
    ..lineTo(14, 8.5)
    ..relativeLineTo(4.8, 0)
    ..moveTo(9, 12.5)
    ..relativeLineTo(6, 0)
    ..moveTo(9, 16)
    ..relativeLineTo(4, 0);

  static final briefcase = Path()
    ..addRRect(_rounded(3.5, 7, 17, 12.5, 2.5))
    ..moveTo(9, 7)
    ..lineTo(9, 5.5)
    ..arcToPoint(const Offset(10.5, 4), radius: const Radius.circular(1.5))
    ..relativeLineTo(3, 0)
    ..arcToPoint(const Offset(15, 5.5), radius: const Radius.circular(1.5))
    ..lineTo(15, 7)
    ..moveTo(3.5, 12.5)
    ..relativeLineTo(17, 0);

  static final bookmark = Path()
    ..moveTo(6.5, 5)
    ..arcToPoint(const Offset(8, 3.5), radius: const Radius.circular(1.5))
    ..relativeLineTo(8, 0)
    ..arcToPoint(const Offset(17.5, 5), radius: const Radius.circular(1.5))
    ..relativeLineTo(0, 15.5)
    ..lineTo(12, 16.6)
    ..relativeLineTo(-5.5, 3.9)
    ..close();

  static final calendar = Path()
    ..addRRect(_rounded(3.5, 5, 17, 15.5, 3))
    ..moveTo(3.5, 10)
    ..relativeLineTo(17, 0)
    ..moveTo(8, 3)
    ..relativeLineTo(0, 4)
    ..moveTo(16, 3)
    ..relativeLineTo(0, 4);

  static final people = () {
    const head = Radius.circular(3.5);
    const shoulders = Radius.circular(6.5);
    return Path()
      ..addOval(Rect.fromCircle(center: const Offset(9, 8.5), radius: 3.5))
      ..moveTo(2.5, 20)
      ..arcToPoint(const Offset(15.5, 20), radius: shoulders)
      ..moveTo(16, 5.2)
      ..arcToPoint(const Offset(16, 11.8), radius: head)
      ..moveTo(18.5, 14.5)
      ..arcToPoint(const Offset(21.5, 20), radius: shoulders);
  }();

  /// The corners of a code with the line that reads it.
  static final scan = () {
    const corner = Radius.circular(2);
    return Path()
      ..moveTo(4, 8)
      ..lineTo(4, 6)
      ..arcToPoint(const Offset(6, 4), radius: corner)
      ..relativeLineTo(2, 0)
      ..moveTo(16, 4)
      ..relativeLineTo(2, 0)
      ..arcToPoint(const Offset(20, 6), radius: corner)
      ..relativeLineTo(0, 2)
      ..moveTo(20, 16)
      ..relativeLineTo(0, 2)
      ..arcToPoint(const Offset(18, 20), radius: corner)
      ..relativeLineTo(-2, 0)
      ..moveTo(8, 20)
      ..relativeLineTo(-2, 0)
      ..arcToPoint(const Offset(4, 18), radius: corner)
      ..relativeLineTo(0, -2)
      ..moveTo(4, 12)
      ..relativeLineTo(16, 0);
  }();

  static final link = () {
    const bend = Radius.circular(4.5);
    return Path()
      ..moveTo(10, 14)
      ..relativeArcToPoint(const Offset(6.4, 0), radius: bend, clockwise: false)
      ..relativeLineTo(3, -3)
      ..relativeArcToPoint(
        const Offset(-6.4, -6.4),
        radius: bend,
        clockwise: false,
      )
      ..relativeLineTo(-1.1, 1.1)
      ..moveTo(14, 10)
      ..relativeArcToPoint(
        const Offset(-6.4, 0),
        radius: bend,
        clockwise: false,
      )
      ..relativeLineTo(-3, 3)
      ..relativeArcToPoint(
        const Offset(6.4, 6.4),
        radius: bend,
        clockwise: false,
      )
      ..relativeLineTo(1.1, -1.1);
  }();

  /// The keys for a code.
  static final keys = () {
    final path = Path();
    for (final y in [6.0, 12.0, 18.0]) {
      for (final x in [6.0, 12.0, 18.0]) {
        path.addOval(Rect.fromCircle(center: Offset(x, y), radius: .5));
      }
    }
    return path;
  }();

  static final bars = Path()
    ..moveTo(4, 20.5)
    ..relativeLineTo(16, 0)
    ..addRRect(_rounded(5.5, 11, 3, 6.5, 1))
    ..addRRect(_rounded(10.5, 5.5, 3, 12, 1))
    ..addRRect(_rounded(15.5, 8.5, 3, 9, 1));

  static final back = Path()
    ..moveTo(19.5, 12)
    ..relativeLineTo(-15, 0)
    ..moveTo(10.5, 5.5)
    ..lineTo(4, 12)
    ..relativeLineTo(6.5, 6.5);

  static final plus = Path()
    ..moveTo(12, 5)
    ..relativeLineTo(0, 14)
    ..moveTo(5, 12)
    ..relativeLineTo(14, 0);

  static RRect _rounded(double x, double y, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
}
