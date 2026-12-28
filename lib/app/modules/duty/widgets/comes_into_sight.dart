import 'dart:async';

import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/widgets.dart';

/// Moves the page to its [child] as soon as that [isDue], and once only: what
/// somebody came for may stand further down and still be on its way.
class ComesIntoSight extends StatefulWidget {
  const ComesIntoSight({
    super.key,
    required this.isDue,
    required this.onDone,
    required this.child,
  });

  final bool isDue;
  final VoidCallback onDone;
  final Widget child;

  @override
  State<ComesIntoSight> createState() => _ComesIntoSightState();
}

class _ComesIntoSightState extends State<ComesIntoSight> {
  @override
  void initState() {
    super.initState();
    _bringUp();
  }

  @override
  void didUpdateWidget(ComesIntoSight oldWidget) {
    super.didUpdateWidget(oldWidget);
    _bringUp();
  }

  void _bringUp() {
    if (!widget.isDue) return;
    widget.onDone();
    // Where it stands is known once the page is laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          context,
          duration: DuoMotion.durationOf(context),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
