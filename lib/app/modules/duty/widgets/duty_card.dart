import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// The frame every card of the duty space has.
class DutyCardFrame extends StatelessWidget {
  const DutyCardFrame({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.fromLTRB(16, 12, 16, 0),
    this.padding = const EdgeInsets.all(18),
  });

  final EdgeInsets margin;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // In the dark, a sheet has the color of a card.
    final isOnItsColor =
        Material.maybeOf(context)?.color == colors.subtleSurface;
    return Padding(
      padding: margin,
      // What is pressed on it shows on it.
      child: Material(
        color: colors.subtleSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: isOnItsColor
              ? BorderSide(color: colors.border)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A card of the duty space under its calendar.
class DutyCard extends StatelessWidget {
  const DutyCard({
    super.key,
    required this.title,
    required this.child,
    this.note,
    this.badge,
    this.isBadgeGood = false,
    this.margin = const EdgeInsets.fromLTRB(16, 12, 16, 0),
  });

  final EdgeInsets margin;
  final String title;
  final String? note;

  /// Something about to run out, or done with [isBadgeGood].
  final String? badge;
  final bool isBadgeGood;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    return DutyCardFrame(
      margin: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  // Only large text needs another line.
                  stacksForText(context) ? AppUtils.keepWords(title) : title,
                  semanticsLabel: title,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.4,
                  ),
                ),
              ),
              if (badge case final badge?)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isBadgeGood ? duty.okSurface : colors.accentSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      color: isBadgeGood ? duty.ok : colors.accent,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                ),
            ],
          ),
          if (note case final note?) ...[
            const SizedBox(height: 2),
            Text(
              AppUtils.keepWords(note),
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class DutyCardButton extends StatelessWidget {
  const DutyCardButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18, color: colors.text),
      label: Text(label),
      style: TextButton.styleFrom(
        backgroundColor: colors.surface,
        foregroundColor: colors.text,
        side: BorderSide(color: colors.border),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.fromLTRB(13, 0, 16, 0),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
