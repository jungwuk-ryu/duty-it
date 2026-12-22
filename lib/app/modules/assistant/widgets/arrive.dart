import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:flutter/material.dart';

/// Makes [child] arrive once: rising into place as it fades in, and, with
/// [grow], opening the room it takes so that what is below moves aside
/// smoothly instead of jumping.
class Arrive extends StatefulWidget {
  const Arrive({
    super.key,
    required this.child,
    this.play = true,
    this.delay = Duration.zero,
    this.duration = AssistantMotion.rise,
    this.rise = 16,
    this.scale = 1,
    this.grow = false,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;

  /// Arrives. Otherwise [child] is simply there.
  final bool play;
  final Duration delay;
  final Duration duration;
  final double rise;

  /// How small it starts, growing to its size.
  final double scale;
  final bool grow;

  /// Where it grows from.
  final Alignment alignment;

  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: AssistantMotion.arrive,
  );
  bool _started = false;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    if (!widget.play) _controller.value = 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !widget.play) return;
    _started = true;
    if (AssistantMotion.reduced(context)) {
      _controller.value = 1;
      return;
    }
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _wait = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The same tree before, during and after, so that what is inside keeps
    // its state.
    Widget result = AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        final t = _curve.value;
        final opacity = Curves.easeOut.transform(
          _controller.value.clamp(0.0, 1.0),
        );
        Widget moved = Transform.translate(
          offset: Offset(0, widget.rise * (1 - t)),
          child: child,
        );
        if (widget.scale != 1) {
          moved = Transform.scale(
            scale: widget.scale + (1 - widget.scale) * t,
            alignment: widget.alignment,
            child: moved,
          );
        }
        return Opacity(opacity: opacity.clamp(0.0, 1.0), child: moved);
      },
      child: widget.child,
    );
    if (widget.grow) {
      result = GrowTransition(sizeFactor: _curve, child: result);
    }
    return result;
  }
}

/// Opens the room [child] takes as [sizeFactor] runs to 1, as
/// [SizeTransition] does, but cuts [child] off only at its foot and only
/// while the room opens: a card's shadow shows beside it as it comes and
/// all around it once it is in.
class GrowTransition extends AnimatedWidget {
  const GrowTransition({
    super.key,
    required Animation<double> sizeFactor,
    this.alignment = AlignmentDirectional.topStart,
    this.child,
  }) : super(listenable: sizeFactor);

  final AlignmentGeometry alignment;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final factor = math.max((listenable as Animation<double>).value, 0.0);
    return ClipRect(
      clipper: const _FootClipper(),
      clipBehavior: factor < 1 ? Clip.hardEdge : Clip.none,
      child: Align(alignment: alignment, heightFactor: factor, child: child),
    );
  }
}

/// Clips at the bottom only, leaving room above and beside for shadows.
class _FootClipper extends CustomClipper<Rect> {
  const _FootClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, -size.height, size.width * 2, size.height);

  @override
  bool shouldReclip(_FootClipper oldClipper) => false;
}

/// Shows [child], and when its key changes, lets the new one rise into place
/// as the one before rises away and fades.
class RisingSwitcher extends StatelessWidget {
  const RisingSwitcher({
    super.key,
    required this.child,
    this.alignment = AlignmentDirectional.centerStart,
    this.duration = const Duration(milliseconds: 450),
  });

  /// What shows now, keyed by what it says.
  final Widget child;
  final AlignmentGeometry alignment;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final current = child.key;
    return AnimatedSwitcher(
      duration: AssistantMotion.reduced(context) ? Duration.zero : duration,
      switchInCurve: AssistantMotion.arrive,
      switchOutCurve: Curves.easeOut,
      layoutBuilder: (current, previous) =>
          Stack(alignment: alignment, children: [...previous, ?current]),
      transitionBuilder: (child, animation) {
        final entering = child.key == current;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: Offset(0, entering ? .45 : -.3),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
