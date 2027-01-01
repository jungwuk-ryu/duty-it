import 'package:flutter/material.dart';

/// Comes up into its place while [animation] is between [from] and [to].
class Rise extends StatelessWidget {
  const Rise({
    super.key,
    required this.animation,
    required this.from,
    required this.to,
    this.distance = 18,
    this.scale = 1,
    required this.child,
  });

  final Animation<double> animation;
  final double from;
  final double to;
  final double distance;

  /// How large it is at first, as a share of its size.
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final risen = Interval(
        from,
        to,
        curve: Curves.easeOutCubic,
      ).transform(animation.value);
      return Opacity(
        opacity: risen,
        child: Transform.translate(
          offset: Offset(0, (1 - risen) * distance),
          child: Transform.scale(
            scale: scale + (1 - scale) * risen,
            child: child,
          ),
        ),
      );
    },
  );
}
