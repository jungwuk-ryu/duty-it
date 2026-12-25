import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:flutter/material.dart';

/// Softens content scrolled under top chrome: the blur and tint are strongest
/// at the screen edge and fade out toward the content.
class DuitScrollEdgeBlur extends StatelessWidget {
  const DuitScrollEdgeBlur({super.key, this.fadeExtent});

  /// With a value, the blur and tint keep their full strength down to this
  /// distance from the bottom and fade out over it, for chrome whose own
  /// controls sit at its foot, such as pinned tabs. Without one, they fade
  /// over the whole height.
  final double? fadeExtent;

  // Fewer bands leave a visible step where the faintest blur meets sharp text.
  static const _bands = 10;
  static const _maxSigma = 14.0;
  static const _tint = .72;

  @override
  Widget build(BuildContext context) {
    final tint = Theme.of(context).scaffoldBackgroundColor;
    final fade = fadeExtent;
    if (DuitGlass.prefersOpaque(context)) {
      final fill = ColoredBox(color: tint);
      if (fade == null) return fill;
      return Padding(
        padding: EdgeInsets.only(bottom: fade),
        child: fill,
      );
    }
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight;
          // The part kept at full strength, above the part that fades.
          final held = fade == null ? 0.0 : math.max(0.0, height - fade);
          final band = (height - held) / _bands;
          final fadeStart = held / height;
          final tints = held > 0
              // The tint stays up while the blur falls away, so content
              // leaving the blur is not left as a dark smear.
              ? [_tint, _tint, _tint * .75, 0.0]
              : [_tint, _tint / 2, 0.0];
          return Stack(
            fit: StackFit.expand,
            children: [
              if (held > 0) _blur(top: 0, height: held, sigma: _maxSigma),
              // Each band blurs a little less than the one above it. They are
              // not grouped: a shared backdrop applies only one blur strength.
              for (var i = 0; i < _bands; i++)
                if (_sigma(i) > .1)
                  _blur(top: held + i * band, height: band, sigma: _sigma(i)),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      for (final alpha in tints) tint.withValues(alpha: alpha),
                    ],
                    stops: held > 0
                        ? [0, fadeStart, (fadeStart + 1) / 2, 1]
                        : const [0, .45, 1],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static Widget _blur({
    required double top,
    required double height,
    required double sigma,
  }) {
    return Positioned(
      top: top,
      left: 0,
      right: 0,
      // Overlap the next band so pixel rounding leaves no unblurred seam
      // between them.
      height: height + 1,
      child: ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  /// Eases in so the blur builds gradually from the content edge.
  static double _sigma(int band) {
    final fromBottom = 1 - (band + .5) / _bands;
    return _maxSigma * fromBottom * fromBottom;
  }
}
