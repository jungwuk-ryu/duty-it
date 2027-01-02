import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

/// How far [at] is between two moments, from 0 to 1.
double passed(double at, double from, double to, [Curve curve = _soft]) =>
    curve.transform(((at - from) / (to - from)).clamp(0.0, 1.0));
const _soft = Curves.easeInOutCubic;

/// There from one moment to another, coming and going gently.
double during(double at, double from, double to, [double fade = .08]) =>
    math.min(passed(at, from, from + fade), 1 - passed(at, to - fade, to));

/// A drawn phone to play something on.
class GuidePhone extends StatelessWidget {
  const GuidePhone({super.key, required this.wallpaper, required this.child});

  /// What is on its screen has this size.
  static const screen = Size(216, 320);
  static const _rim = 7.0;
  static const size = Size(216 + 2 * _rim, 320 + 2 * _rim);

  final List<Color> wallpaper;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: size.width,
    height: size.height,
    padding: const EdgeInsets.all(_rim),
    decoration: BoxDecoration(
      color: const Color(0xFF15171C),
      borderRadius: BorderRadius.circular(38),
      boxShadow: const [
        BoxShadow(
          color: Color(0x33141C28),
          blurRadius: 30,
          offset: Offset(0, 14),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(31),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: wallpaper,
          ),
        ),
        child: child,
      ),
    ),
  );
}

/// An app among others, none of which is anybody's.
class GuideIcon extends StatelessWidget {
  const GuideIcon({super.key, required this.index, this.size = 34});

  final int index;
  final double size;

  static const _looks = [
    (Color(0xFF7FB2F5), Icons.wb_sunny_rounded),
    (Color(0xFF8BD3A8), Icons.chat_bubble_rounded),
    (Color(0xFFF7B27A), Icons.photo_rounded),
    (Color(0xFFB7A4F0), Icons.music_note_rounded),
    (Color(0xFFF39AAE), Icons.favorite_rounded),
    (Color(0xFF8FC9D9), Icons.map_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final (color, icon) = _looks[index % _looks.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * .27),
      ),
      child: Icon(icon, size: size * .52, color: const Color(0xE6FFFFFF)),
    );
  }
}

/// The app's own icon.
class GuideAppIcon extends StatelessWidget {
  const GuideAppIcon({super.key, this.size = 30});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(size * .27)),
    // It is white, and so are sheets.
    foregroundDecoration: BoxDecoration(
      border: Border.all(color: const Color(0x14141C28)),
      borderRadius: BorderRadius.circular(size * .27),
    ),
    child: Image.asset(
      Assets.icons.appIcon.path,
      width: size,
      height: size,
      cacheWidth: (size * 4).round(),
      filterQuality: FilterQuality.medium,
    ),
  );
}

/// A sheet over the lower part of the screen, [open] from 0 to 1.
class GuideSheet extends StatelessWidget {
  const GuideSheet({
    super.key,
    required this.open,
    required this.height,
    required this.child,
  });

  final double open;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: -height * (1 - open) - 1,
    height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: const [BoxShadow(color: Color(0x29141C28), blurRadius: 24)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 7),
          Center(
            child: Container(
              width: 30,
              height: 4,
              decoration: BoxDecoration(
                color: context.colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    ),
  );
}

/// The apps that have widgets, with this one among them, [pressed] or not.
class GuideAppRows extends StatelessWidget {
  const GuideAppRows({super.key, required this.pressed, this.count = 4});

  final bool pressed;
  final int count;

  static const height = 38.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      children: [
        for (var row = 0; row < count; row++)
          Container(
            height: height,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: row == 1 && pressed ? colors.mutedSurface : null,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              spacing: 9,
              children: [
                if (row == 1)
                  const GuideAppIcon(size: 26)
                else
                  GuideIcon(index: row + 2, size: 26),
                if (row == 1)
                  Text('듀잇', style: guideText(context, 12))
                else
                  Container(
                    width: 46 + 12.0 * (row % 3),
                    height: 7,
                    decoration: BoxDecoration(
                      color: colors.mutedSurface,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

TextStyle guideText(
  BuildContext context,
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w700,
}) => TextStyle(
  color: color ?? context.colors.text,
  fontSize: size,
  fontWeight: weight,
  letterSpacing: -.2,
  height: 1.3,
);

/// Where a finger goes, and what it does there.
typedef FingerMove = ({
  /// When it is there, and when it goes on.
  double from,
  double to,
  Offset place,

  /// When it is down, if at all.
  double? down,
  double? up,
});

/// A finger that taps, holds and drags its way through what is shown.
class GuideFinger extends StatelessWidget {
  const GuideFinger({super.key, required this.at, required this.moves});

  final double at;

  /// In order. Between two of them it moves on if they are close in time, and
  /// is lifted from the glass if they are not.
  final List<FingerMove> moves;

  static const _size = 30.0;
  static const _together = .22;

  @override
  Widget build(BuildContext context) {
    var seen = 0.0, press = 0.0, hold = 0.0;
    var place = moves.first.place;
    for (final (index, move) in moves.indexed) {
      final next = index + 1 < moves.length ? moves[index + 1] : null;
      final before = index > 0 ? moves[index - 1] : null;
      final comesOver = before != null && move.from - before.to < _together;
      final goesOn = next != null && next.from - move.to < _together;
      final start = comesOver ? before.to : move.from - .1;
      final end = goesOn ? move.to : move.to + .1;
      if (at < start || at > end) continue;
      place = comesOver
          ? Offset.lerp(before.place, move.place, passed(at, start, move.from))!
          : move.place;
      seen = math.min(
        comesOver ? 1 : passed(at, start, move.from),
        goesOn ? 1 : 1 - passed(at, move.to, end),
      );
      if ((move.down, move.up) case (final down?, final up?)) {
        press = math.min(
          passed(at, down - .05, down),
          1 - passed(at, up, up + .05),
        );
        // Neither a short tap nor what is pushed along has a ring to fill.
        if (up - down case final long when long > .3 && long < 1) {
          hold = press * passed(at, down, up, Curves.linear);
        }
      }
    }
    if (seen == 0) return const SizedBox.shrink();
    return Positioned(
      left: place.dx - _size / 2,
      top: place.dy - _size / 2,
      child: Opacity(
        opacity: seen,
        child: Transform.scale(
          scale: 1.12 - .24 * press,
          child: CustomPaint(
            size: const Size.square(_size),
            painter: _FingerPainter(press: press, hold: hold),
          ),
        ),
      ),
    );
  }
}

class _FingerPainter extends CustomPainter {
  const _FingerPainter({required this.press, required this.hold});

  final double press;
  final double hold;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    canvas
      ..drawCircle(
        center.translate(0, 3),
        radius,
        Paint()
          ..color = const Color(0x40141C28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..drawCircle(
        center,
        radius,
        Paint()
          ..color = Color.lerp(
            const Color(0xB3FFFFFF),
            const Color(0xF2FFFFFF),
            press,
          )!,
      )
      ..drawCircle(
        center,
        radius - .75,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0x33141C28),
      );
    if (hold == 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius + 5),
      -math.pi / 2,
      2 * math.pi * hold,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3
        ..color = AppColors.white,
    );
  }

  @override
  bool shouldRepaint(_FingerPainter oldDelegate) =>
      oldDelegate.press != press || oldDelegate.hold != hold;
}
