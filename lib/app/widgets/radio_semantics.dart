import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Tells screen readers that [child] is one of several choices of which only
/// one can hold, and whether it is the one.
class RadioSemantics extends StatelessWidget {
  const RadioSemantics({
    super.key,
    required this.isChosen,
    required this.child,
  });

  final bool isChosen;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    inMutuallyExclusiveGroup: true,
    checked: isChosen,
    // iOS keeps quiet about what is checked among such choices and goes by
    // this. Android would say it twice. Flutter's own Radio does the same.
    selected: switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => isChosen,
      _ => null,
    },
    child: child,
  );
}
