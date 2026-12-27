import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A pill above a list that keeps only a part of it while it is on.
class FilterSwitch extends StatelessWidget {
  const FilterSwitch({
    super.key,
    required this.label,
    required this.spoken,
    required this.isOn,
    required this.onTap,
    this.leading,
  });

  final String label;

  /// What it keeps, for a screen reader.
  final String spoken;
  final bool isOn;
  final VoidCallback onTap;

  /// Shows whether it is on by itself, so the pill stays gray. Without it the
  /// pill takes the accent color.
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (ink, fill, line) = switch ((isOn, leading == null)) {
      (true, true) => (colors.accent, colors.accentSurface, colors.accent),
      (true, false) => (colors.text, colors.mutedSurface, colors.mutedSurface),
      (false, true) => (colors.secondaryText, colors.canvas, colors.border),
      (false, false) => (colors.muted, colors.canvas, colors.border),
    };
    void tap() {
      HapticFeedback.selectionClick();
      onTap();
    }

    return Semantics(
      label: spoken,
      toggled: isOn,
      // Without it iOS reads a switch that cannot be used.
      enabled: true,
      onTap: tap,
      excludeSemantics: true,
      child: CategoryTag(
        compact: true,
        name: label,
        isSelected: isOn,
        leading: leading,
        textColor: ink,
        backgroundColor: fill,
        borderColor: line,
        onTap: tap,
      ),
    );
  }
}
