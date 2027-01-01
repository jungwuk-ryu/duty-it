import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/material.dart';

/// How much there is of something: the number large, and a mark for each one.
class PlusMeasure extends StatelessWidget {
  const PlusMeasure({
    super.key,
    required this.mark,
    required this.label,
    required this.number,
    required this.unit,
    required this.count,
    required this.first,
    required this.isUse,
    required this.note,
    required this.spoken,
  });

  /// A small picture of what it is about.
  final Widget mark;
  final String label;

  /// Set large, with the [unit] behind it.
  final String number;
  final String unit;

  /// How many marks there are, and how many of them stand out from the rest:
  /// what has been used, or else what there is without paying.
  final int count;
  final int first;

  /// Whether the marks show what has been used.
  final bool isUse;
  final String note;

  /// All of it, for those who do not see it.
  final String spoken;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // What one gets on top has the color. What one has anyway has none.
    final (strong, pale) = isUse
        ? (_coral, colors.border)
        : (colors.icon.withValues(alpha: .45), _coral);
    return Semantics(
      container: true,
      label: spoken,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
          decoration: BoxDecoration(
            color: colors.mutedSurface,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                spacing: 6,
                children: [
                  mark,
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  text: number,
                  children: [
                    TextSpan(
                      text: unit,
                      style: TextStyle(
                        color: isUse ? colors.muted : null,
                        fontSize: isUse ? 15 : null,
                        fontWeight: isUse ? FontWeight.w600 : null,
                      ),
                    ),
                  ],
                ),
                style: TextStyle(
                  color: colors.text,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.6,
                  height: 1.35,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 9),
              TweenAnimationBuilder<double>(
                key: ValueKey(isUse),
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, shown, _) => CustomPaint(
                  size: const Size.fromHeight(_Marks.height),
                  painter: _Marks(
                    count: count,
                    first: math.min(first, count),
                    strong: strong,
                    pale: pale,
                    shown: shown,
                  ),
                ),
              ),
              const SizedBox(height: 9),
              Text(
                AppUtils.keepWords(note),
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _coral = Color(0xFFF2776C);

/// A mark for each, in rows. They come up one after another.
class _Marks extends CustomPainter {
  const _Marks({
    required this.count,
    required this.first,
    required this.strong,
    required this.pale,
    required this.shown,
  });

  static const height = 33.0;

  /// More than so many would be too small to tell apart.
  static const _most = 100;

  final int count;
  final int first;
  final Color strong;
  final Color pale;

  /// How far they have come up.
  final double shown;

  @override
  void paint(Canvas canvas, Size size) {
    if (count > _most) return _paintBar(canvas, size);
    final (perRow, rows, gap) = switch (count) {
      <= 20 => (10, 2, 4.0),
      <= 60 => (15, 4, 3.0),
      _ => (20, 5, 2.0),
    };
    final width = (size.width - gap * (perRow - 1)) / perRow;
    final tall = (size.height - gap * (rows - 1)) / rows;
    final radius = Radius.circular(math.min(5, math.min(width, tall) / 2.4));
    for (var i = 0; i < count; i++) {
      final color = i < first ? strong : pale;
      // Each has its own short while, one a little after the other.
      final light = ((shown * (count + 12) - i) / 12).clamp(0.0, 1.0);
      if (light == 0) return;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset(i % perRow * (width + gap), i ~/ perRow * (tall + gap)) &
              Size(width, tall),
          radius,
        ),
        Paint()..color = color.withValues(alpha: color.a * light),
      );
    }
  }

  void _paintBar(Canvas canvas, Size size) {
    const tall = 14.0;
    final track = RRect.fromRectAndRadius(
      Offset.zero & Size(size.width, tall),
      const Radius.circular(tall / 2),
    );
    canvas
      ..save()
      ..clipRRect(track)
      ..drawRect(track.outerRect, Paint()..color = pale)
      ..drawRect(
        Offset.zero & Size(size.width * first / count * shown, tall),
        Paint()..color = strong,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Marks oldDelegate) =>
      count != oldDelegate.count ||
      first != oldDelegate.first ||
      strong != oldDelegate.strong ||
      pale != oldDelegate.pale ||
      shown != oldDelegate.shown;
}
