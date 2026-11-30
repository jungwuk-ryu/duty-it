import 'dart:ui' as ui;

import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:flutter/material.dart';

/// Softens content scrolled under top chrome: the blur and tint are strongest
/// at the screen edge and fade out toward the content.
class DuitScrollEdgeBlur extends StatelessWidget {
  const DuitScrollEdgeBlur({super.key});

  // Fewer bands leave a visible step where the faintest blur meets sharp text.
  static const _bands = 10;
  static const _maxSigma = 14.0;

  @override
  Widget build(BuildContext context) {
    final tint = Theme.of(context).scaffoldBackgroundColor;
    if (DuitGlass.prefersOpaque(context)) return ColoredBox(color: tint);
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final band = constraints.maxHeight / _bands;
          return Stack(
            fit: StackFit.expand,
            children: [
              // Each band blurs a little less than the one above it. They are
              // not grouped: a shared backdrop applies only one blur strength.
              for (var i = 0; i < _bands; i++)
                if (_sigma(i) > .1)
                  Positioned(
                    top: i * band,
                    left: 0,
                    right: 0,
                    // Overlap the next band so pixel rounding leaves no
                    // unblurred seam between them.
                    height: band + 1,
                    child: ClipRect(
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(
                          sigmaX: _sigma(i),
                          sigmaY: _sigma(i),
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      tint.withValues(alpha: .72),
                      tint.withValues(alpha: .36),
                      tint.withValues(alpha: 0),
                    ],
                    stops: const [0, .45, 1],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Eases in so the blur builds gradually from the content edge.
  static double _sigma(int band) {
    final fromBottom = 1 - (band + .5) / _bands;
    return _maxSigma * fromBottom * fromBottom;
  }
}
