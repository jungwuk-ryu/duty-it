import 'package:flutter/material.dart';

/// A round button in the bar over a calendar. More around it answers to a
/// finger than can be seen.
class BarCircle extends StatelessWidget {
  const BarCircle({
    super.key,
    required this.label,
    this.value,
    required this.onTap,
    this.isOn,
    this.color,
    this.rim,
    required this.child,
  });

  static const size = 34.0;

  /// What a screen reader says for it.
  final String label;
  final String? value;
  final VoidCallback onTap;

  /// For one that stays pressed.
  final bool? isOn;
  final Color? color;
  final Color? rim;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    toggled: isOn,
    enabled: true,
    label: label,
    value: value,
    excludeSemantics: true,
    onTap: onTap,
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: rim == null ? null : Border.all(color: rim!, width: 2),
            ),
            child: child,
          ),
        ),
      ),
    ),
  );
}
