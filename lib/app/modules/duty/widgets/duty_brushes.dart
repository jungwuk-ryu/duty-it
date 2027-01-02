import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_icon.dart';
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
    this.onHold,
    this.isNamed = false,
  });

  /// Null for the eraser.
  final DutyType? type;
  final bool isSelected;
  final VoidCallback onTap;

  /// Where the duty itself can be changed.
  final VoidCallback? onHold;

  /// Has its name beside the letter, for those who do not know the letters
  /// yet.
  final bool isNamed;

  static const height = 46.0;
  static const minWidth = 50.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = this.type;
    if (isNamed && type != null) {
      return DutyChoice(
        label: type.name,
        isSelected: isSelected,
        leading: DutyTile(type, size: 28),
        onTap: onTap,
      );
    }
    return RadioSemantics(
      isChosen: isSelected,
      child: Semantics(
        label: type?.name ?? '지우개',
        excludeSemantics: true,
        onTap: onTap,
        onLongPress: onHold,
        onLongPressHint: onHold == null ? null : '고치기',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onLongPress: onHold,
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
                    child: Center(
                      child: DecorIcon(
                        DecorSign.eraser,
                        size: 24,
                        color: colors.text,
                      ),
                    ),
                  )
                : DutyFill.of(
                    type,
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

/// A choice in words among [DutyBrush]es, as high as they are.
class DutyChoice extends StatelessWidget {
  const DutyChoice({
    super.key,
    required this.label,
    required this.onTap,
    this.isSelected,
    this.leading,
    this.isCentered = false,
  });

  final String label;

  /// Null for one that is not to be had.
  final VoidCallback? onTap;

  /// Null for one that leads to more to choose from.
  final bool? isSelected;
  final Widget? leading;

  /// For one that fills its place in a grid.
  final bool isCentered;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isOn = isSelected ?? false;
    final choice = Semantics(
      label: label,
      button: isSelected == null,
      enabled: onTap == null ? false : null,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          constraints: const BoxConstraints(minHeight: DutyBrush.height),
          padding: EdgeInsets.fromLTRB(leading == null ? 14 : 8, 6, 14, 6),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: isOn ? colors.text : colors.border,
              width: isOn ? 2 : 1,
              strokeAlign: BorderSide.strokeAlignCenter,
            ),
          ),
          child: Row(
            mainAxisSize: isCentered ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: isCentered
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            spacing: 8,
            children: [
              ?leading,
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: onTap == null
                        ? colors.disabled
                        : leading == null && !isOn
                        ? colors.secondaryText
                        : colors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.2,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return switch (isSelected) {
      null => choice,
      final isSelected => RadioSemantics(isChosen: isSelected, child: choice),
    };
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
    this.isNamed = false,
    this.others = const [],
  });

  final List<DutyType> types;
  final String? selected;
  final bool canErase;

  /// Null to leave the day empty.
  final ValueChanged<String?> onSelected;
  final bool isNamed;

  /// What else there is to choose.
  final List<Widget> others;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: isNamed ? 7 : 4,
    runSpacing: isNamed ? 7 : 6,
    children: [
      for (final type in types)
        DutyBrush(
          type: type,
          isSelected: type.id == selected,
          onTap: () => onSelected(type.id),
          isNamed: isNamed,
        ),
      if (canErase)
        DutyBrush(type: null, isSelected: false, onTap: () => onSelected(null)),
      ...others,
    ],
  );
}
