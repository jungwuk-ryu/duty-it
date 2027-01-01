import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_ribbon.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// The day ahead as one strip under the countdown: the shift, the sleep and
/// the way there, with now running along it. The words around it say the same,
/// so a screen reader passes over it.
class DutyRibbonStrip extends StatelessWidget {
  const DutyRibbonStrip({
    super.key,
    required this.ribbon,
    required this.now,
    required this.sky,
  });

  final DutyRibbon ribbon;
  final DateTime now;
  final DutySky sky;

  @override
  Widget build(BuildContext context) {
    // Its labels share one line; larger ones would push each other off it.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(double.infinity, 44 + scaler.scale(16)),
        painter: _RibbonPainter(
          ribbon: ribbon,
          now: now,
          sky: sky,
          scaler: scaler,
        ),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter({
    required this.ribbon,
    required this.now,
    required this.sky,
    required this.scaler,
  });

  final DutyRibbon ribbon;
  final DateTime now;
  final DutySky sky;
  final TextScaler scaler;

  static const _barTop = 25.0;
  static const _barHeight = 12.0;
  static const _radius = Radius.circular(6);

  /// On the sky the duties keep one set of colors, light or dark.
  static const _duty = {
    DutyKind.day: [Color(0xFFFFE493), Color(0xFFFFBF3F)],
    DutyKind.evening: [Color(0xFFFFC0AE), Color(0xFFFF8A6A)],
    DutyKind.night: [Color(0xFF7076FF), Color(0xFF3C42D4)],
  };
  static const _education = [Color(0xFFF1F3F7), Color(0xFFD9DEE7)];
  static const _amber = Color(0xFFFFB020);

  @override
  void paint(Canvas canvas, Size size) {
    double x(DateTime time) => ribbon.at(time) * size.width;
    RRect bar(double from, double to, {double top = _barTop, double? height}) =>
        RRect.fromLTRBR(
          from,
          top,
          to,
          top + (height ?? _barHeight),
          height == null ? _radius : Radius.circular(height / 2),
        );

    canvas.drawRRect(bar(0, size.width), Paint()..color = sky.track);
    for (final span in ribbon.spans) {
      final from = x(span.from);
      final to = x(span.to);
      if (to - from < 1) continue;
      final shape = bar(from, to);
      switch (span.use) {
        case RibbonUse.duty:
          canvas.drawRRect(
            shape,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: _duty[span.type?.kind] ?? _education,
              ).createShader(shape.outerRect),
          );
          // What of it is over.
          if (span.from.isBefore(now) && now.isBefore(span.to)) {
            canvas.drawRRect(
              bar(from, x(now)),
              Paint()..color = const Color(0x4DFFFFFF),
            );
          }
        case RibbonUse.sleep:
          canvas.drawRRect(shape, Paint()..color = sky.sleep);
        case RibbonUse.shortSleep:
          canvas.drawRRect(
            shape,
            Paint()..color = _amber.withValues(alpha: .35),
          );
          _hatch(canvas, shape, _amber.withValues(alpha: .85), 6, 3);
        case RibbonUse.nap:
          canvas.drawRRect(shape, Paint()..color = sky.nap);
        case RibbonUse.commute:
          _hatch(canvas, shape, sky.ink.withValues(alpha: .5), 5, 2);
        case RibbonUse.drowsy:
          final dash = Paint()
            ..color = sky.isLight ? const Color(0xFFB36B00) : _amber
            ..strokeWidth = 3;
          for (var at = from; at < to; at += 6) {
            canvas.drawLine(
              Offset(at, _barTop - 4.5),
              Offset(math.min(at + 3, to), _barTop - 4.5),
              dash,
            );
          }
      }
    }
    _paintMarks(canvas, size, x);
    _paintLabels(canvas, size, x);
    _paintNow(canvas, x(now));
  }

  void _hatch(
    Canvas canvas,
    RRect shape,
    Color color,
    double step,
    double width,
  ) {
    canvas
      ..save()
      ..clipRRect(shape);
    final line = Paint()
      ..color = color
      ..strokeWidth = width;
    final bounds = shape.outerRect;
    for (
      var at = bounds.left - bounds.height;
      at < bounds.right;
      at += step * math.sqrt2
    ) {
      canvas.drawLine(
        Offset(at, bounds.bottom + 1),
        Offset(at + bounds.height + 2, bounds.top - 1),
        line,
      );
    }
    canvas.restore();
  }

  static IconData _icon(RibbonMark mark) => switch (mark) {
    RibbonMark.leave => Icons.directions_walk_rounded,
    RibbonMark.wake => Icons.wb_sunny_rounded,
    RibbonMark.caffeine => Icons.local_cafe_rounded,
  };

  /// The time to leave matters most, then waking, then coffee. One too close
  /// to another, or to now, is left out.
  void _paintMarks(Canvas canvas, Size size, double Function(DateTime) x) {
    final placed = <double>[];
    final points = [...ribbon.points]
      ..sort((a, b) => a.mark.index.compareTo(b.mark.index));
    for (final point in points) {
      final at = ribbon.at(point.at);
      if ((at - ribbon.at(now)).abs() < .045) continue;
      if (placed.any((other) => (other - at).abs() < .07)) continue;
      placed.add(at);
      final center = Offset(x(point.at).clamp(10.0, size.width - 10), 10);
      canvas.drawCircle(center, 10, Paint()..color = sky.chip);
      final icon = _icon(point.mark);
      final glyph = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: 12,
            height: 1,
            color: sky.ink,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      glyph.paint(canvas, center - Offset(glyph.width / 2, glyph.height / 2));
    }
  }

  void _paintLabels(Canvas canvas, Size size, double Function(DateTime) x) {
    final half = now.subtract(const Duration(minutes: 30));
    final labels = <(DateTime, String, double)>[
      for (final span in ribbon.spans)
        if (span.use == RibbonUse.duty) ...[
          (span.from, DutyWords.clockOf(span.from), 5),
          (span.to, DutyWords.clockOf(span.to), 4),
        ] else if (span.use == RibbonUse.nap)
          (span.from, '${DutyWords.clockOf(span.from)} 낮잠', 2),
      for (final point in ribbon.points)
        if (point.mark == RibbonMark.leave)
          (point.at, '${DutyWords.clockOf(point.at)} 출발', 3)
        else if (point.mark == RibbonMark.wake)
          (point.at, '${DutyWords.clockOf(point.at)} 기상', 2.5),
    ];
    // What is over gives way to what is ahead.
    double weight((DateTime, String, double) label) =>
        label.$1.isBefore(half) ? label.$3 / 2 : label.$3;
    labels.sort((a, b) => weight(b).compareTo(weight(a)));
    final taken = <(double, double)>[];
    for (final (time, words, _) in labels) {
      if (time.isBefore(ribbon.from) || time.isAfter(ribbon.to)) continue;
      final text = TextPainter(
        text: TextSpan(
          text: words,
          style: TextStyle(
            fontFamily: FontFamily.pretendard,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: sky.ink.withValues(alpha: .9),
          ),
        ),
        textScaler: scaler,
        textDirection: TextDirection.ltr,
      )..layout();
      if (text.width > size.width) continue;
      final left = (x(time) - text.width / 2).clamp(
        0.0,
        size.width - text.width,
      );
      final right = left + text.width;
      if (taken.any((other) => left < other.$2 + 6 && right > other.$1 - 6)) {
        continue;
      }
      taken.add((left, right));
      text.paint(canvas, Offset(left, _barTop + _barHeight + 5));
    }
  }

  void _paintNow(Canvas canvas, double x) {
    canvas.drawLine(
      Offset(x, _barTop - 6),
      Offset(x, _barTop + _barHeight + 6),
      Paint()
        ..color = sky.ink
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    final center = Offset(x, _barTop + _barHeight / 2);
    canvas
      ..drawCircle(center, 9, Paint()..color = const Color(0xB3FFFFFF))
      ..drawCircle(
        center,
        6.5,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.24, -.36),
            radius: .8,
            colors: [Color(0xFFFFF0F0), Color(0xFFFFB9BE), Color(0xFFF2848C)],
            stops: [0, .58, 1],
          ).createShader(Rect.fromCircle(center: center, radius: 6.5)),
      );
  }

  @override
  bool shouldRepaint(_RibbonPainter oldDelegate) =>
      ribbon != oldDelegate.ribbon ||
      now != oldDelegate.now ||
      sky != oldDelegate.sky ||
      scaler != oldDelegate.scaler;
}
