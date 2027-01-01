import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// A page that goes on step by step. The way back leads through the steps, and
/// off the page from the first one.
class SteppedPage extends StatelessWidget {
  const SteppedPage({
    super.key,
    required this.step,
    required this.isFirst,
    required this.onBack,
    required this.child,
  });

  /// What tells one step from another.
  final Object step;
  final bool isFirst;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: isFirst,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) onBack();
    },
    child: ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: AnimatedSwitcher(
        duration: DuoMotion.durationOf(context),
        child: KeyedSubtree(key: ValueKey(step), child: child),
      ),
    ),
  );
}
