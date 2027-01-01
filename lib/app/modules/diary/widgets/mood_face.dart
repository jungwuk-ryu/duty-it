import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/paper_inks.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// How a day was, in one face.
class MoodFace extends StatelessWidget {
  const MoodFace(this.mood, {super.key, required this.size});

  final DiaryMood mood;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _FacePainter(mood));
}

/// The faces to choose from. Tapping the one that is on takes it off.
class MoodRow extends StatelessWidget {
  const MoodRow({
    super.key,
    required this.mood,
    required this.inks,
    required this.onChanged,
  });

  final DiaryMood? mood;
  final PaperInks inks;
  final ValueChanged<DiaryMood?> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: '그날 기분',
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        for (final mood in DiaryMood.values)
          Expanded(
            child: _MoodButton(
              mood,
              inks: inks,
              isOn: mood == this.mood,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(mood == this.mood ? null : mood);
              },
            ),
          ),
      ],
    ),
  );
}

class _MoodButton extends StatelessWidget {
  const _MoodButton(
    this.mood, {
    required this.inks,
    required this.isOn,
    required this.onTap,
  });

  final DiaryMood mood;
  final PaperInks inks;
  final bool isOn;
  final VoidCallback onTap;

  static const _lean = -6 * math.pi / 180;

  /// Without its colors.
  static const _gray = ColorFilter.matrix([
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    const face = 34.0;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    const shape = BorderRadius.all(Radius.circular(14));
    return Semantics(
      button: true,
      selected: isOn,
      child: Material(
        color: isOn ? inks.fill : Colors.transparent,
        borderRadius: shape,
        child: InkWell(
          onTap: onTap,
          borderRadius: shape,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 62),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 3,
              children: [
                AnimatedScale(
                  scale: isOn ? 1.14 : 1,
                  duration: duration,
                  curve: Curves.easeOutBack,
                  child: AnimatedRotation(
                    turns: isOn ? _lean / (2 * math.pi) : 0,
                    duration: duration,
                    curve: Curves.easeOutBack,
                    child: isOn
                        ? MoodFace(mood, size: face)
                        : Opacity(
                            opacity: .55,
                            child: ColorFiltered(
                              colorFilter: _gray,
                              child: MoodFace(mood, size: face),
                            ),
                          ),
                  ),
                ),
                // All five stand in one line, however large the text is.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    mood.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: isOn ? inks.text : inks.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round face, drawn on a square of 40.
class _FacePainter extends CustomPainter {
  const _FacePainter(this.mood);

  final DiaryMood mood;

  static (Color fill, Color ink) _colorsOf(DiaryMood mood) => switch (mood) {
    DiaryMood.good => (const Color(0xFFFFD86B), const Color(0xFF6B4200)),
    DiaryMood.proud => (const Color(0xFFFFB98A), const Color(0xFF7A2E00)),
    DiaryMood.ok => (const Color(0xFFBDEBD8), const Color(0xFF0B5640)),
    DiaryMood.tired => (const Color(0xFFDCD4FA), const Color(0xFF3C2A8C)),
    DiaryMood.sad => (const Color(0xFFC7DCFB), const Color(0xFF173F80)),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final (color, ink) = _colorsOf(mood);
    final fill = Paint()..color = ink;
    Paint line(double width) => Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final pen = line(2.4);

    canvas
      ..save()
      ..scale(size.width / 40, size.height / 40)
      ..drawCircle(const Offset(20, 20), 17, Paint()..color = color)
      ..drawCircle(const Offset(20, 20), 17, line(2));

    void eyes() {
      canvas
        ..drawCircle(const Offset(14, 17), 2.2, fill)
        ..drawCircle(const Offset(26, 17), 2.2, fill);
    }

    /// A bow from [from] on, [width] wide and bent by [depth].
    void bow(Offset from, double width, double depth) => canvas.drawPath(
      Path()
        ..moveTo(from.dx, from.dy)
        ..relativeQuadraticBezierTo(width / 2, depth, width, 0),
      pen,
    );

    switch (mood) {
      case DiaryMood.good:
        eyes();
        bow(const Offset(13, 24), 14, 7);
      case DiaryMood.proud:
        bow(const Offset(10.5, 18), 7, -4.5);
        bow(const Offset(22.5, 18), 7, -4.5);
        final cheek = Paint()..color = const Color(0x8CFF7E7E);
        canvas
          ..drawPath(
            Path()
              ..moveTo(13.5, 23.5)
              ..relativeLineTo(13, 0)
              ..relativeQuadraticBezierTo(-.8, 6.5, -6.5, 6.5)
              ..relativeQuadraticBezierTo(-5.7, 0, -6.5, -6.5)
              ..close(),
            fill,
          )
          ..drawCircle(const Offset(10, 24), 2.4, cheek)
          ..drawCircle(const Offset(30, 24), 2.4, cheek);
      case DiaryMood.ok:
        eyes();
        canvas.drawLine(const Offset(14.5, 26), const Offset(25.5, 26), pen);
      case DiaryMood.tired:
        canvas
          ..drawLine(const Offset(10.5, 18), const Offset(16.5, 18), pen)
          ..drawLine(const Offset(23.5, 18), const Offset(29.5, 18), pen)
          ..drawOval(
            Rect.fromCenter(
              center: const Offset(20, 26.5),
              width: 5.2,
              height: 6,
            ),
            fill,
          )
          // Asleep on its feet.
          ..drawPath(
            Path()
              ..moveTo(29, 6)
              ..relativeLineTo(4.5, 0)
              ..relativeLineTo(-4.5, 4.5)
              ..relativeLineTo(4.5, 0),
            line(1.8),
          );
      case DiaryMood.sad:
        eyes();
        bow(const Offset(13.5, 28), 13, -6);
        canvas.drawPath(
          Path()
            ..moveTo(10, 20.5)
            ..relativeQuadraticBezierTo(-2, 3.4, 0, 4.6)
            ..relativeQuadraticBezierTo(2, -1.2, 0, -4.6)
            ..close(),
          Paint()..color = const Color(0xFF5AA2F0),
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FacePainter oldDelegate) => oldDelegate.mood != mood;
}

/// A face, or a pen where none was chosen.
class MoodMark extends StatelessWidget {
  const MoodMark(
    this.mood, {
    super.key,
    this.size = 30,
    this.icon = Icons.edit_rounded,
  });

  final DiaryMood? mood;
  final double size;

  /// Where there is no [mood].
  final IconData icon;

  @override
  Widget build(BuildContext context) => switch (mood) {
    final mood? => Semantics(
      label: '기분 ${mood.label}',
      child: MoodFace(mood, size: size),
    ),
    null => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.colors.mutedSurface,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: size * .55, color: context.colors.icon),
    ),
  };
}
