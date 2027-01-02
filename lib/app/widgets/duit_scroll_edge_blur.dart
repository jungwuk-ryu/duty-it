import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:flutter/material.dart';

/// Softens content scrolled under top chrome: the blur and tint are strongest
/// at the screen edge and fade out toward the content.
class DuitScrollEdgeBlur extends StatelessWidget {
  const DuitScrollEdgeBlur({super.key, this.fadeExtent, this.strength = 1});

  /// With a value, the blur and tint keep their full strength down to this
  /// distance from the bottom and fade out over it, for chrome whose own
  /// controls sit at its foot, such as pinned tabs. Without one, they fade
  /// over the whole height.
  final double? fadeExtent;

  /// How far it has come in. An [Opacity] around it would leave it nothing to
  /// blur.
  final double strength;

  @override
  Widget build(BuildContext context) {
    final tint = Theme.of(context).scaffoldBackgroundColor;
    final fade = fadeExtent;
    if (DuitGlass.prefersOpaque(context)) {
      final fill = ColoredBox(color: tint.withValues(alpha: strength));
      if (fade == null) return fill;
      return Padding(
        padding: EdgeInsets.only(bottom: fade),
        child: fill,
      );
    }
    // Softer where it fades all the way: half blurred, a page reads on.
    final sigma = fade == null ? 7.0 : 12.0;
    return IgnorePointer(
      child: ClipRect(
        // Everything behind is read and blurred once, and then thinned out
        // toward the content. Each blur of its own strength would be read
        // and drawn anew in every frame of a scroll.
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: CustomPaint(
            painter: _EdgePainter(tint: tint, fade: fade, strength: strength),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

/// Thins out the blur it is painted on, and lays the tint over it.
class _EdgePainter extends CustomPainter {
  const _EdgePainter({
    required this.tint,
    required this.fade,
    required this.strength,
  });

  final Color tint;
  final double? fade;
  final double strength;

  static const _tint = .72;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final held = switch (fade) {
      final fade? when size.height > 0 =>
        math.max(0.0, size.height - fade) / size.height,
      _ => 0.0,
    };
    Shader down(List<(double, double)> stops) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        for (final (_, alpha) in stops)
          tint.withValues(alpha: alpha * strength),
      ],
      stops: [for (final (at, _) in stops) at],
    ).createShader(area);
    double within(double part) => held + (1 - held) * part;
    canvas
      ..drawRect(
        area,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = down(
            held > 0
                ? [(0, 1), (within(.35), 1), (within(.7), .6), (1, 0)]
                : [(0, 1), (.3, .95), (.55, .45), (.8, .1), (1, 0)],
          ),
      )
      ..drawRect(
        area,
        Paint()
          ..shader = down(
            held > 0
                // The tint stays up while the blur falls away, so content
                // leaving the blur is not left as a dark smear.
                ? [(0, _tint), (held, _tint), (within(.5), _tint * .75), (1, 0)]
                : [(0, _tint), (.45, _tint / 2), (1, 0)],
          ),
      );
  }

  @override
  bool shouldRepaint(_EdgePainter oldDelegate) =>
      tint != oldDelegate.tint ||
      fade != oldDelegate.fade ||
      strength != oldDelegate.strength;
}
