import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// An arrow beside a sheet's heading, to the day or month before or after.
class StepButton extends StatelessWidget {
  const StepButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;

  /// Null where it goes no further.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    icon: Icon(
      icon,
      size: 26,
      color: onTap == null ? context.colors.disabled : context.colors.text,
    ),
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
  );
}
