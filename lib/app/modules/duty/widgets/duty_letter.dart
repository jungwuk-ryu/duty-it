import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:flutter/material.dart';

/// The letter a ward writes for a duty, sized so that `D`, `교` and `D12`
/// weigh the same.
class DutyLetterText extends StatelessWidget {
  const DutyLetterText(this.type, {super.key, this.size = 16, this.color});

  final DutyType type;

  /// The size of a single Latin letter.
  final double size;
  final Color? color;

  static double sizeFor(String letter, double size) {
    final hangul = letter.runes.any((rune) => rune >= 0x1100);
    return switch (letter.runes.length) {
      1 => hangul ? size * .875 : size,
      2 => size * (hangul ? .75 : .8125),
      _ => size * (hangul ? .625 : .6875),
    };
  }

  @override
  Widget build(BuildContext context) => Text(
    type.letter,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.visible,
    // The box around it does not grow, so neither does it.
    textScaler: TextScaler.noScaling,
    style: TextStyle(
      color: color ?? DutyColors.of(context).toneFor(type).ink,
      fontSize: sizeFor(type.letter, size),
      fontWeight: FontWeight.w800,
      letterSpacing: type.letter.length > 1 ? -.4 : -.1,
      height: 1.2,
    ),
  );
}

/// How a duty is filled in, on the calendar and everywhere else: hatched for
/// a standby, in dashes for a letter nobody explained.
class DutyFill extends StatelessWidget {
  const DutyFill({
    super.key,
    required this.kind,
    required this.radius,
    this.child,
  }) : type = null;

  /// In the color [type] was given.
  DutyFill.of(DutyType this.type, {super.key, required this.radius, this.child})
    : kind = type.kind;

  final DutyType? type;
  final DutyKind kind;
  final double radius;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = DutyColors.of(context);
    final tone = switch (type) {
      final type? => colors.toneFor(type),
      null => colors.toneOf(kind),
    };
    if (kind == DutyKind.unknown) {
      return CustomPaint(
        painter: DashedOutlinePainter(
          color: context.colors.icon,
          radius: radius,
        ),
        child: child,
      );
    }
    final fill = DecoratedBox(
      decoration: BoxDecoration(
        gradient: tone.fill,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
    if (kind != DutyKind.call) return fill;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: CustomPaint(
        painter: HatchPainter(base: tone.top, line: tone.bottom),
        child: child,
      ),
    );
  }
}

/// Slanted stripes, for what is only partly so.
class HatchPainter extends CustomPainter {
  const HatchPainter({
    required this.base,
    required this.line,
    this.width = 4,
    this.step = 11.3,
  });

  final Color base;
  final Color line;
  final double width;

  /// From one stripe to the next, along the edge.
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    final stripe = Paint()
      ..color = line
      ..strokeWidth = width;
    for (var x = -size.height; x < size.width + 4; x += step) {
      canvas.drawLine(
        Offset(x, size.height + 2),
        Offset(x + size.height + 4, -2),
        stripe,
      );
    }
  }

  @override
  bool shouldRepaint(HatchPainter oldDelegate) =>
      base != oldDelegate.base ||
      line != oldDelegate.line ||
      width != oldDelegate.width ||
      step != oldDelegate.step;
}

/// A rounded outline in dashes, for a day nothing is known of.
class DashedOutlinePainter extends CustomPainter {
  const DashedOutlinePainter({
    required this.color,
    required this.radius,
    this.width = 1.5,
    this.dash = 4,
    this.gap = 3.5,
  });

  final Color color;
  final double radius;
  final double width;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= width || size.height <= width) return;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(width / 2),
          Radius.circular(radius - width / 2),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final metric in outline.computeMetrics()) {
      // Whole dashes only, so that none meets its neighbor at the start.
      final count = (metric.length / (dash + gap)).round();
      final step = metric.length / count;
      for (var i = 0; i < count; i++) {
        canvas.drawPath(
          metric.extractPath(i * step, i * step + step * dash / (dash + gap)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(DashedOutlinePainter oldDelegate) =>
      color != oldDelegate.color || radius != oldDelegate.radius;
}

/// A square with the duty's letter, for lists, brushes and headings.
class DutyTile extends StatelessWidget {
  const DutyTile(this.type, {super.key, this.size = 40, this.radius});

  /// Null for a day with no duty yet.
  final DutyType? type;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final type = this.type;
    final corner = radius ?? size * .32;
    return SizedBox.square(
      dimension: size,
      child: type == null
          ? CustomPaint(
              painter: DashedOutlinePainter(
                color: DutyColors.of(context).outline,
                radius: corner,
              ),
            )
          : DutyFill.of(
              type,
              radius: corner,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: DutyLetterText(type, size: size * .42),
                ),
              ),
            ),
    );
  }
}
