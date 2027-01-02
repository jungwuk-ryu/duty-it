import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/paper_inks.dart';
import 'package:flutter/material.dart';

/// Paper to write on, with what is printed on it.
class PaperPainter extends CustomPainter {
  const PaperPainter(this.paper, {required this.isNight});

  final PlainPaper paper;
  final bool isNight;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final (:ground, :pattern) = paper.groundAt(isNight: isNight);
    canvas.drawRect(bounds, Paint()..color = ground);
    final ink = Paint()..color = pattern;

    /// Specks at [at] in tiles of [every].
    void specks(
      Size every,
      Offset at,
      double radius, {
      double? width,
      Color? color,
    }) {
      final paint = color == null ? ink : (Paint()..color = color);
      for (var x = at.dx; x < size.width + every.width; x += every.width) {
        for (var y = at.dy; y < size.height + every.height; y += every.height) {
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(x, y),
              width: (width ?? radius) * 2,
              height: radius * 2,
            ),
            paint,
          );
        }
      }
    }

    void fade(Color top, Color bottom) => canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(bounds),
    );

    switch (paper) {
      case PlainPaper.grid:
        for (var x = 13.0; x < size.width; x += 14) {
          canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), ink);
        }
        for (var y = 13.0; y < size.height; y += 14) {
          canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), ink);
        }
      case PlainPaper.dot:
        specks(const Size.square(12), Offset.zero, 1.3);
      case PlainPaper.line:
        for (var y = 23.0; y < size.height; y += 24) {
          canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), ink);
        }
      case PlainPaper.kraft:
        specks(const Size(23, 17), const Offset(6.9, 6.8), .65, width: 1.95);
        specks(const Size(31, 29), const Offset(21.7, 20.3), .55, width: 1.3);
        specks(const Size(11, 13), const Offset(5.5, 6.5), .85);
      case PlainPaper.night:
        fade(ground, PaperInks.nightSkyFoot);
        const every = Size(140, 120);
        for (final (x, y, radius, color) in const [
          (.12, .18, 1.3, Color(0xE6FFFFFF)),
          (.63, .09, 1.0, Color(0xB3FFFFFF)),
          (.82, .41, 1.6, Color(0xFFFFE7A0)),
          (.33, .67, 1.0, Color(0x99FFFFFF)),
          (.51, .88, 1.3, Color(0xCCFFFFFF)),
        ]) {
          specks(
            every,
            Offset(x * every.width, y * every.height),
            radius,
            color: color,
          );
        }
      case PlainPaper.snow:
        const every = Size(52, 56);
        specks(every, const Offset(14, 18), 2.3);
        specks(every, const Offset(40, 44), 1.7);
        specks(every, const Offset(30, 8), 1.2);
      case PlainPaper.dusk || PlainPaper.blank:
        fade(ground, pattern);
    }
  }

  @override
  bool shouldRepaint(PaperPainter oldDelegate) =>
      oldDelegate.paper != paper || oldDelegate.isNight != isNight;
}
