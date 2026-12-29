import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// An amount changed in even steps, with what it is for beside it.
class StepperRow extends StatelessWidget {
  const StepperRow({
    super.key,
    required this.title,
    required this.value,
    required this.words,
    required this.onChanged,
    this.note,
    this.step = 5,
    this.min = 0,
    this.max = 180,
    this.first,
  });

  final String title;
  final String? note;

  /// Null until the person says.
  final int? value;

  /// How an amount reads, and what it says while there is none.
  final String Function(int? value) words;
  final ValueChanged<int> onChanged;
  final int step;
  final int min;
  final int max;

  /// Where a first tap takes it, one step above [min] unless set.
  final int? first;

  /// The next amount up or down, on an even step.
  int _next(int by) {
    final value = this.value ?? min;
    if (this.value == null && first != null) return first!;
    // Rounded down and up rather than towards nothing: an amount may be below
    // it.
    final steps = by > 0
        ? (value / step).floor() + 1
        : (value / step).ceil() - 1;
    return (steps * step).clamp(min, max);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final value = this.value;
    void change(int by) {
      HapticFeedback.selectionClick();
      onChanged(_next(by));
    }

    final canLess = value != null && value > min;
    final canMore = value == null || value < max;
    return Semantics(
      container: true,
      label: title,
      hint: note,
      value: words(value),
      increasedValue: canMore ? words(_next(1)) : null,
      decreasedValue: canLess ? words(_next(-1)) : null,
      onIncrease: canMore ? () => change(1) : null,
      onDecrease: canLess ? () => change(-1) : null,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                  if (note case final note?)
                    Text(
                      note,
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _StepButton(
              icon: Icons.remove_rounded,
              onTap: canLess ? () => change(-1) : null,
            ),
            Container(
              constraints: const BoxConstraints(minWidth: 76),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                words(value),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: value == null ? colors.muted : colors.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  height: 1.3,
                ),
              ),
            ),
            _StepButton(
              icon: Icons.add_rounded,
              onTap: canMore ? () => change(1) : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.mutedSurface,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox.square(
          dimension: 44,
          child: Icon(
            icon,
            size: 20,
            color: onTap == null ? colors.disabled : colors.text,
          ),
        ),
      ),
    );
  }
}
