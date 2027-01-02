import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A condition a list is kept to.
class FilterCondition<F> {
  const FilterCondition({
    required this.name,
    required this.label,
    required this.without,
    this.icon,
  });

  /// What it is about, as the filter page has it: `지역`.
  final String name;

  /// What it asks for: `서울`.
  final String label;

  /// The filter once it is let go of.
  final F without;
  final IconData? icon;
}

/// The conditions a list is kept to that its own controls do not show, each
/// with a button that lets go of it.
class FilterConditionChips<F> extends StatelessWidget {
  const FilterConditionChips({
    super.key,
    required this.conditions,
    required this.onChanged,
  });

  final List<FilterCondition<F>> conditions;

  /// Takes the filter without the condition let go of.
  final ValueChanged<F> onChanged;

  /// The chips by themselves, for a line that has more on it.
  static List<Widget> each<F>(
    List<FilterCondition<F>> conditions, {
    required ValueChanged<F> onChanged,
  }) => [
    for (final condition in conditions)
      _ConditionChip(
        condition,
        key: ValueKey((condition.name, condition.label)),
        onDeleted: () => onChanged(condition.without),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    if (conditions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: each(conditions, onChanged: onChanged),
      ),
    );
  }
}

class _ConditionChip extends StatelessWidget {
  const _ConditionChip(this.condition, {super.key, required this.onDeleted});

  final FilterCondition<Object?> condition;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) {
    final FilterCondition(:name, :label, :icon) = condition;
    // Has a long name in full. It is read out in full as it is.
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Chip(
        avatar: icon == null ? null : Icon(icon, color: context.colors.icon),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        deleteIcon: const Icon(Icons.close_rounded, size: 17),
        deleteButtonTooltipMessage: '$name 필터 해제',
        onDeleted: () {
          HapticFeedback.selectionClick();
          onDeleted();
        },
      ),
    );
  }
}
