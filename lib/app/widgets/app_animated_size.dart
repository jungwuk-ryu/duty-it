import 'package:flutter/widgets.dart';

/// An [AnimatedSize] for what opens and closes in a column. For those who have
/// motion turned off it changes at once.
class AppAnimatedSize extends StatelessWidget {
  const AppAnimatedSize({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.easeOutCubic,
    this.alignment = Alignment.topCenter,
    this.onEnd,
  });

  final Widget child;
  final Duration duration;
  final Curve curve;
  final AlignmentGeometry alignment;

  /// Called once it has its new size.
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return AnimatedSize(
      // With no duration at all it would finish within its own layout, which
      // Flutter does not allow.
      duration: media.disableAnimations || media.accessibleNavigation
          ? const Duration(milliseconds: 1)
          : duration,
      curve: curve,
      alignment: alignment,
      onEnd: onEnd,
      child: child,
    );
  }
}
