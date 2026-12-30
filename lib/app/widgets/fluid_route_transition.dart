import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/touch_origin.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:get/get.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

/// Opens a route as a drop that spreads out of the touch that opened it, over
/// the blurred screen below, and draws it back into that spot as it closes.
///
/// Parts of the route can arrive after its surface with [FluidEntrance].
class FluidRouteTransition extends CustomTransition {
  /// The route's transition duration, within which the motion's spring
  /// settles.
  static const duration = Duration(milliseconds: 520);

  @override
  Widget buildTransition(
    BuildContext context,
    Curve? curve,
    Alignment? alignment,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _FluidRouteFrame(animation: animation, child: child);
  }
}

/// Lets a part of a [FluidRouteTransition] route arrive after its surface
/// spreads, one [order] after another, and leave before the surface draws
/// back. Elsewhere it shows [child] as it is.
class FluidEntrance extends StatelessWidget {
  const FluidEntrance({super.key, required this.order, required this.child})
    : _isGlass = false;

  /// For a part made of [DuitGlass], which cannot be faded as others are.
  const FluidEntrance.glass({
    super.key,
    required this.order,
    required this.child,
  }) : _isGlass = true;

  final int order;
  final bool _isGlass;
  final Widget child;

  static const _rise = 18.0;

  @override
  Widget build(BuildContext context) {
    final progress = context
        .dependOnInheritedWidgetOfExactType<_FluidScope>()
        ?.progress;
    if (progress == null) return child;
    final start = math.min(.24 + .06 * order, .6);
    final interval = Interval(start, start + .4, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final t = interval.transform(progress.value.clamp(0.0, 1.0));
        final moved = Transform.translate(
          offset: Offset(0, _rise * (1 - t)),
          child: child,
        );
        return _isGlass
            ? LiquidGlassVisibility(visibility: t, child: moved)
            : Opacity(opacity: t, child: moved);
      },
      child: child,
    );
  }
}

class _FluidScope extends InheritedWidget {
  const _FluidScope({required this.progress, required super.child});

  final Animation<double> progress;

  @override
  bool updateShouldNotify(_FluidScope oldWidget) =>
      oldWidget.progress != progress;
}

class _FluidRouteFrame extends StatefulWidget {
  const _FluidRouteFrame({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_FluidRouteFrame> createState() => _FluidRouteFrameState();
}

class _FluidRouteFrameState extends State<_FluidRouteFrame> {
  static const _seedExtent = 48.0;
  static const _maxBlurSigma = 16.0;

  // Kept from the opening touch, so the route closes back into the same spot.
  final Offset? _touch = TouchOrigin.recent();
  NavigatorState? _navigator;
  late _FluidProgress _progress;

  bool _followsFinger() => _navigator?.userGestureInProgress ?? false;

  @override
  void initState() {
    super.initState();
    _progress = _FluidProgress(widget.animation, _followsFinger);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _navigator = Navigator.maybeOf(context);
  }

  @override
  void didUpdateWidget(_FluidRouteFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _progress.dispose();
      _progress = _FluidProgress(widget.animation, _followsFinger);
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Reduced motion keeps the same tree, so the route's state survives the
    // setting changing, and crossfades instead of moving.
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, content) => LayoutBuilder(
        builder: (context, constraints) =>
            _frame(context, constraints.biggest, still, content!),
      ),
      child: _FluidScope(
        progress: still ? kAlwaysCompleteAnimation : _progress,
        child: RepaintBoundary(child: widget.child),
      ),
    );
  }

  Widget _frame(BuildContext context, Size size, bool still, Widget content) {
    final settled = widget.animation.isCompleted;
    // The spring may overshoot; the surface may, the content does not.
    final p = still ? 1.0 : _progress.value;
    final open = p.clamp(0.0, 1.0);
    final touch = _touch;
    final origin = touch == null
        // Without a touch it rises from the bottom edge, like a sheet.
        ? Offset(size.width / 2, size.height)
        : Offset(
            touch.dx.clamp(0.0, size.width),
            touch.dy.clamp(0.0, size.height),
          );
    final seed = Rect.fromCenter(
      center: origin,
      width: _seedExtent,
      height: _seedExtent,
    );
    final rect = Rect.lerp(seed, Offset.zero & size, p)!;
    // A capsule at the touch that squares off as it fills the screen.
    final radius = rect.shortestSide / 2 * (1 - open);
    final scale = ui.lerpDouble(.9, 1, Curves.easeOut.transform(open))!;
    return Stack(
      fit: StackFit.expand,
      children: [
        _Backdrop(t: settled || still ? 0 : open, maxSigma: _maxBlurSigma),
        Opacity(
          // The seed fades rather than popping in or out at the touch.
          opacity: still ? widget.animation.value : (p / .08).clamp(0.0, 1.0),
          child: ClipRRect(
            clipper: _RRectClipper(
              RRect.fromRectAndRadius(rect, Radius.circular(radius)),
            ),
            clipBehavior: settled || still ? Clip.none : Clip.antiAlias,
            child: ColoredBox(
              color: context.colors.canvas,
              child: Transform.scale(
                scale: scale,
                alignment: Alignment(
                  origin.dx / size.width * 2 - 1,
                  origin.dy / size.height * 2 - 1,
                ),
                child: Opacity(
                  opacity: still ? 1 : ((open - .1) / .4).clamp(0.0, 1.0),
                  // Glass finds the background behind it while it fades.
                  child: ColoredBox(
                    color: context.colors.canvas,
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Blurs and dims the screen the route opens over, while it moves.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.t, required this.maxSigma});

  final double t;
  final double maxSigma;

  @override
  Widget build(BuildContext context) {
    if (t <= 0) return const SizedBox.shrink();
    final opaque = DuitGlass.prefersOpaque(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tintAlpha = opaque ? .9 : (dark ? .4 : .5);
    final scrim = ColoredBox(
      color: context.colors.canvas.withValues(alpha: tintAlpha * t),
    );
    if (opaque) return scrim;
    final sigma = maxSigma * t;
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: scrim,
      ),
    );
  }
}

class _RRectClipper extends CustomClipper<RRect> {
  const _RRectClipper(this.rrect);

  final RRect rrect;

  @override
  RRect getClip(Size size) => rrect;

  @override
  bool shouldReclip(_RRectClipper oldClipper) => oldClipper.rrect != rrect;
}

/// The route's progress along a spring, or along the finger while a back
/// swipe drives it.
class _FluidProgress extends Animation<double>
    with AnimationWithParentMixin<double> {
  _FluidProgress(this.parent, this._followsFinger) {
    _track(parent.status);
    parent.addStatusListener(_track);
  }

  @override
  final Animation<double> parent;
  final ValueGetter<bool> _followsFinger;

  static const _curve = _SpringCurve();

  // The way the motion set out. Turned back before it settles, the route
  // keeps this mapping and heads back from where it is instead of jumping to
  // the other way's.
  AnimationStatus? _heading;

  void _track(AnimationStatus status) {
    _heading = switch (status) {
      AnimationStatus.forward || AnimationStatus.reverse => _heading ?? status,
      AnimationStatus.dismissed || AnimationStatus.completed => null,
    };
  }

  void dispose() => parent.removeStatusListener(_track);

  @override
  double get value {
    final t = parent.value;
    if (_followsFinger()) return t;
    return (_heading ?? parent.status) == AnimationStatus.reverse
        ? 1 - _curve.transform(1 - t)
        : _curve.transform(t);
  }
}

/// A slightly underdamped spring sampled over [FluidRouteTransition.duration]:
/// quick to move, then settling softly instead of easing to a stop.
class _SpringCurve extends Curve {
  const _SpringCurve();

  static final _spring = SpringSimulation(
    SpringDescription.withDampingRatio(mass: 1, stiffness: 180, ratio: .82),
    0,
    1,
    0,
  );

  @override
  double transformInternal(double t) => _spring.x(
    t *
        FluidRouteTransition.duration.inMicroseconds /
        Duration.microsecondsPerSecond,
  );
}
