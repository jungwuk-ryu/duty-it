import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:flutter/material.dart';

/// A strip of tape with something written on it, or a bare line for the
/// writing.
class TapeStrip extends StatelessWidget {
  const TapeStrip({
    super.key,
    required this.pattern,
    this.text = '',
    this.height = 21,
    this.fontSize = 12,
    this.isNight,
  }) : _isTitle = false;

  /// As long as its words, for the head of a month.
  const TapeStrip.title({
    super.key,
    required this.pattern,
    required this.text,
    required this.height,
    required this.fontSize,
    this.isNight,
  }) : _isTitle = true;

  final TapePattern pattern;
  final String text;
  final double height;
  final double fontSize;
  final bool _isTitle;

  /// Whether it lies on something dark. Follows the theme if not said.
  final bool? isNight;

  static Color _inkOf(TapePattern pattern) => switch (pattern) {
    TapePattern.stripe => const Color(0xFF5A231B),
    TapePattern.dot => const Color(0xFF15385F),
    TapePattern.check => const Color(0xFF173F24),
    TapePattern.snowy => const Color(0xFF132F55),
    TapePattern.starry => AppColors.white,
    TapePattern.ribbon => const Color(0xFF5A1835),
    TapePattern.ink => AppColors.black,
  };

  @override
  Widget build(BuildContext context) {
    final night = isNight ?? Theme.of(context).brightness == Brightness.dark;
    final isBare = pattern == TapePattern.ink;
    final words = Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      textScaler: TextScaler.noScaling,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: !isBare
            ? _inkOf(pattern)
            : _isTitle
            ? context.colors.text
            : context.colors.secondaryText,
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        letterSpacing: -.2,
        height: 1.2,
      ),
    );
    final strip = SizedBox(
      height: height,
      child: CustomPaint(
        painter: isBare
            ? _LinePainter(context.colors.text.withValues(alpha: .22))
            : TapePainter(pattern),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: _isTitle
                ? 18
                : isBare
                ? 4
                : 8,
          ),
          child: Center(widthFactor: _isTitle ? 1 : null, child: words),
        ),
      ),
    );
    // Bright paper would glare in the dark.
    return night && !isBare && pattern != TapePattern.starry
        ? ColorFiltered(
            colorFilter: const ColorFilter.mode(
              Color(0xFFE6E6E6),
              BlendMode.modulate,
            ),
            child: strip,
          )
        : strip;
  }
}

/// Something to write on: only a line.
class _LinePainter extends CustomPainter {
  const _LinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawLine(
    Offset(5, size.height - 1.75),
    Offset(size.width - 5, size.height - 1.75),
    Paint()
      ..color = color
      ..strokeWidth = 1.5,
  );

  @override
  bool shouldRepaint(_LinePainter oldDelegate) => oldDelegate.color != color;
}

/// Glossy tape with round ends, in one of its patterns.
class TapePainter extends CustomPainter {
  const TapePainter(this.pattern);

  final TapePattern pattern;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      bounds,
      Radius.circular(size.height / 2),
    );
    // A little shorter than the tape, as if it were lifted at its ends.
    canvas
      ..drawRRect(
        shape.deflate(4).shift(const Offset(0, 5)),
        Paint()
          ..color = const Color(0xFF28225A).withValues(alpha: .42)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      )
      ..drawRRect(
        shape.inflate(.5),
        Paint()..color = const Color(0xFF322864).withValues(alpha: .1),
      )
      ..save()
      ..clipRRect(shape);
    _paintPattern(canvas, size);
    canvas
      ..drawRect(bounds, Paint()..shader = _gloss.createShader(bounds))
      ..restore();
  }

  void _paintPattern(Canvas canvas, Size size) {
    void ground(int color) =>
        canvas.drawRect(Offset.zero & size, Paint()..color = Color(color));
    void dots(
      Color color,
      double radius, {
      required Size every,
      required Offset at,
    }) {
      final paint = Paint()..color = color;
      for (var x = at.dx; x < size.width + radius; x += every.width) {
        for (var y = at.dy; y < size.height + radius; y += every.height) {
          canvas.drawCircle(Offset(x, y), radius, paint);
        }
      }
    }

    switch (pattern) {
      case TapePattern.stripe:
        ground(0xFFFFDDD6);
        // Leaning by 35 degrees, six wide.
        const lean = 35 * math.pi / 180;
        final shift = size.height * math.tan(lean);
        const width = 6 / .819152;
        final stripes = Path();
        for (var x = -shift; x < size.width + shift; x += width * 2) {
          stripes.addPolygon([
            Offset(x, size.height),
            Offset(x + width, size.height),
            Offset(x + width + shift, 0),
            Offset(x + shift, 0),
          ], true);
        }
        canvas.drawPath(stripes, Paint()..color = const Color(0xFFFFC3B8));
      case TapePattern.dot:
        ground(0xFFBBD7FB);
        dots(
          AppColors.white,
          2,
          every: const Size.square(10),
          at: const Offset(5, 5),
        );
      case TapePattern.check:
        ground(0xFFDDF6E6);
        final band = Paint()
          ..color = const Color(0xFF46BA82).withValues(alpha: .26);
        for (var x = 0.0; x < size.width; x += 12) {
          canvas.drawRect(Rect.fromLTWH(x, 0, 6, size.height), band);
        }
        for (var y = 0.0; y < size.height; y += 12) {
          canvas.drawRect(Rect.fromLTWH(0, y, size.width, 6), band);
        }
      case TapePattern.snowy:
        ground(0xFFC2D8F2);
        const every = Size.square(11);
        dots(AppColors.white, 1.7, every: every, at: const Offset(5.5, 5.5));
        dots(AppColors.white, 1.2, every: every, at: const Offset(10.5, .5));
      case TapePattern.starry:
        ground(0xFF28326A);
        const every = Size(13, 10);
        dots(
          const Color(0xFFFFE08A),
          1.4,
          every: every,
          at: const Offset(8.5, 8),
        );
        dots(
          AppColors.white.withValues(alpha: .75),
          1,
          every: every,
          at: const Offset(1.5, 2),
        );
      case TapePattern.ribbon:
        ground(0xFFFADCE8);
        final seam = Paint()..color = const Color(0xFFF6CFDF);
        for (var x = 8.0; x < size.width; x += 9) {
          canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), seam);
        }
        canvas.drawRect(
          Rect.fromLTRB(0, size.height * .36, size.width, size.height * .64),
          Paint()..color = const Color(0xFFD65C8C).withValues(alpha: .24),
        );
      case TapePattern.ink:
    }
  }

  LinearGradient get _gloss => pattern == TapePattern.starry
      ? const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x33FFFFFF), Color(0x00FFFFFF), Color(0x38080628)],
          stops: [0, .46, 1],
        )
      : const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x9EFFFFFF),
            Color(0x1AFFFFFF),
            Color(0x00FFFFFF),
            Color(0x1A281E5A),
          ],
          stops: [0, .42, .6, 1],
        );

  @override
  bool shouldRepaint(TapePainter oldDelegate) => oldDelegate.pattern != pattern;
}
