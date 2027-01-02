import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// The frame of a card under the [sky], [fold] of the way to the one line.
class SkyFrame extends StatelessWidget {
  const SkyFrame({
    super.key,
    required this.sky,
    this.fold = 1,
    this.line,
    required this.child,
  });

  final DutySky sky;
  final double fold;

  /// How high the one line of it is, where the card holds more.
  final double? line;
  final Widget child;

  /// How round its corners are, [fold] of the way to the one line.
  static double radiusAt(double fold) => 32 - 5 * fold;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(radiusAt(fold));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D0E163C),
            blurRadius: 30,
            spreadRadius: -16,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: CustomPaint(
          painter: DutySkyPainter(sky: sky, fold: fold, line: line),
          child: child,
        ),
      ),
    );
  }
}

/// Writes in the ink of the [sky].
class SkyInk extends StatelessWidget {
  const SkyInk({super.key, required this.sky, required this.child});

  final DutySky sky;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: DefaultTextStyle.merge(
      style: TextStyle(
        color: sky.ink,
        fontFamily: FontFamily.pretendard,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: sky.ink),
        child: child,
      ),
    ),
  );
}

/// The two lines beside the sun or the moon of a card that is one line high.
class SkyWords extends StatelessWidget {
  const SkyWords({
    super.key,
    required this.sky,
    required this.title,
    required this.detail,
    this.mark,
  });

  final DutySky sky;
  final String title;
  final String detail;

  /// Stands after the title.
  final Widget? mark;

  /// Where they begin, clear of the sun.
  static const left = 65.0;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -.6,
                height: 1.3,
              ),
            ),
          ),
          if (mark case final mark?) ...[const SizedBox(width: 6), mark],
        ],
      ),
      const SizedBox(height: 1),
      Text(
        detail,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: sky.ink.withValues(alpha: .86),
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
    ],
  );
}

/// What it is counted down to, over the countdown itself. With large text it
/// takes a line of its own under the words.
class SkyTimeLeft extends StatelessWidget {
  const SkyTimeLeft({
    super.key,
    required this.sky,
    required this.label,
    required this.parts,
    this.isStacked = false,
  });

  final DutySky sky;
  final String label;
  final List<(int, String)> parts;
  final bool isStacked;

  @override
  Widget build(BuildContext context) {
    final name = Text(
      label,
      style: TextStyle(
        color: sky.ink.withValues(alpha: .86),
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        height: 1.35,
      ),
    );
    final countdown = SkyCountdown(parts, number: 21, unit: 13.5, gap: 5);
    if (!isStacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [name, const SizedBox(height: 1), countdown],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: 8,
          children: [name, countdown],
        ),
      ),
    );
  }
}

/// The numbers of a countdown larger than their units.
class SkyCountdown extends StatelessWidget {
  const SkyCountdown(
    this.parts, {
    super.key,
    required this.number,
    required this.unit,
    required this.gap,
  });

  final List<(int, String)> parts;
  final double number;
  final double unit;
  final double gap;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      for (final (index, (value, name)) in parts.indexed) ...[
        Text(
          '$value',
          style: TextStyle(
            fontSize: number,
            fontWeight: FontWeight.w800,
            letterSpacing: -number * .045,
            height: 1.05,
          ),
        ),
        SizedBox(width: unit * .16),
        Text(
          name,
          style: TextStyle(
            fontSize: unit,
            fontWeight: FontWeight.w700,
            height: 1.05,
          ),
        ),
        if (index < parts.length - 1) SizedBox(width: gap),
      ],
    ],
  );
}
