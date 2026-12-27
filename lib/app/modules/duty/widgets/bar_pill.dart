import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// What the bar on top has to tell between its name and its buttons, in the
/// room they leave.
class BarPill extends StatelessWidget {
  const BarPill({
    super.key,
    required this.label,
    required this.text,
    required this.onTap,
    this.leading,
    this.leadingInset = 5,
  });

  /// What a screen reader says for all of it.
  final String label;
  final InlineSpan text;
  final VoidCallback onTap;
  final Widget? leading;

  /// How far [leading] is from the edge.
  final double leadingInset;

  /// Narrower than this there would be nothing to read on it.
  static const _leastWidth = 84.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < _leastWidth
        ? const SizedBox.shrink()
        : _pill(context.colors),
  );

  Widget _pill(AppPalette colors) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 34,
        padding: EdgeInsets.fromLTRB(
          leading == null ? 12 : leadingInset,
          0,
          11,
          0,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            ?leading,
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  text,
                  maxLines: 1,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.3,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
