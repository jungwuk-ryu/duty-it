import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:flutter/material.dart';

/// One duty to put on a day, by its letter.
class DutyBrush extends StatelessWidget {
  const DutyBrush({
    super.key,
    required this.type,
    required this.isSelected,
    required this.onTap,
  });

  /// Null for the eraser.
  final DutyType? type;
  final bool isSelected;
  final VoidCallback onTap;

  static const height = 46.0;
  static const minWidth = 50.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = this.type;
    return RadioSemantics(
      isChosen: isSelected,
      child: Semantics(
        label: type?.name ?? '지우개',
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: height,
            constraints: const BoxConstraints(minWidth: minWidth),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(
                color: isSelected ? colors.text : Colors.transparent,
                width: 2,
              ),
            ),
            child: type == null
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.mutedSurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.auto_fix_normal_rounded,
                      size: 20,
                      color: colors.secondaryText,
                    ),
                  )
                : DutyFill(
                    kind: type.kind,
                    radius: 12,
                    child: Center(
                      widthFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: DutyLetterText(type, size: 17),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Every duty at once, for choosing one for a single day.
class DutyBrushWrap extends StatelessWidget {
  const DutyBrushWrap({
    super.key,
    required this.types,
    required this.selected,
    required this.canErase,
    required this.onSelected,
  });

  final List<DutyType> types;
  final String? selected;
  final bool canErase;

  /// Null to leave the day empty.
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 6,
    children: [
      for (final type in types)
        DutyBrush(
          type: type,
          isSelected: type.id == selected,
          onTap: () => onSelected(type.id),
        ),
      if (canErase)
        DutyBrush(type: null, isSelected: false, onTap: () => onSelected(null)),
    ],
  );
}
