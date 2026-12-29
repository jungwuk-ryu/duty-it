import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// A button over the whole width of a card. With [isMain] it is what the card
/// is there for.
class WideButton extends StatelessWidget {
  const WideButton({
    super.key,
    required this.label,
    required this.onTap,
    this.spoken,
    this.isMain = false,
  });

  final String label;

  /// Said in place of the [label], where that leaves open what it is about.
  final String? spoken;

  /// Null while it cannot be done.
  final VoidCallback? onTap;
  final bool isMain;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: isMain ? AppColors.white : colors.text,
        backgroundColor: isMain ? AppColors.main : colors.surface,
        side: isMain ? null : BorderSide(color: colors.border),
        minimumSize: const Size.fromHeight(44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(label, semanticsLabel: spoken, textAlign: TextAlign.center),
    );
  }
}
