import 'package:duty_it/app/core/utils/qr_code.dart';
import 'package:flutter/material.dart';

/// [text] as a QR code. It is dark on white in the dark theme as well: many
/// readers do not take it the other way round.
class QrView extends StatelessWidget {
  const QrView(this.text, {super.key, required this.label, this.size = 188});

  final String text;

  /// What a screen reader calls it.
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: label,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: CustomPaint(
        size: Size.square(size),
        painter: _QrPainter(
          QrCode.of(text),
          text: text,
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
        ),
      ),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.code, {required this.text, required this.pixelRatio});

  final QrCode code;
  final String text;
  final double pixelRatio;

  /// So many light modules a reader needs around the code.
  static const _quiet = 4;

  /// The side of the squares in three of the corners.
  static const _corner = 7;

  static const _ink = Color(0xFF17191F);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    // Whole pixels, so that no module comes out thinner than the next.
    final count = code.size + _quiet * 2;
    final unit = (size.width * pixelRatio / count).floor() / pixelRatio;
    final start = (size.width - code.size * unit) / 2;
    canvas.translate(start, start);
    final paint = Paint()
      ..color = _ink
      ..isAntiAlias = false;
    final last = code.size - _corner;
    bool isCorner(int x, int y) =>
        x < _corner && (y < _corner || y >= last) || x >= last && y < _corner;

    for (var y = 0; y < code.size; y++) {
      var from = -1;
      for (var x = 0; x <= code.size; x++) {
        final isDark = x < code.size && code.isDark(x, y) && !isCorner(x, y);
        if (isDark && from < 0) from = x;
        if (!isDark && from >= 0) {
          canvas.drawRect(
            Rect.fromLTRB(from * unit, y * unit, x * unit, (y + 1) * unit),
            paint,
          );
          from = -1;
        }
      }
    }
    for (final (x, y) in [(0, 0), (last, 0), (0, last)]) {
      _drawCorner(canvas, Offset(x * unit, y * unit), unit);
    }
  }

  void _drawCorner(Canvas canvas, Offset at, double unit) {
    final paint = Paint()..color = _ink;
    RRect square(double inset, double radius) => RRect.fromRectAndRadius(
      at + Offset(inset, inset) * unit & Size.square((7 - inset * 2) * unit),
      Radius.circular(radius * unit),
    );
    canvas
      ..drawDRRect(square(0, 1.8), square(1, .9), paint)
      ..drawRRect(square(2, .8), paint);
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) =>
      text != oldDelegate.text || pixelRatio != oldDelegate.pixelRatio;
}
