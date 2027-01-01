import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// Two things to do side by side, the second being what most come for.
class TwoButtons extends StatelessWidget {
  const TwoButtons({
    super.key,
    required this.quiet,
    required this.onQuiet,
    required this.main,
    required this.onMain,
  });

  final String quiet;
  final VoidCallback? onQuiet;
  final String main;
  final VoidCallback? onMain;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    ButtonStyle style(Color ink, Color ground) => TextButton.styleFrom(
      foregroundColor: ink,
      backgroundColor: ground,
      disabledForegroundColor: ink.withValues(alpha: .5),
      disabledBackgroundColor: ground.withValues(alpha: .5),
      minimumSize: const Size.fromHeight(44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        // A button's own style replaces the theme's font.
        fontFamily: FontFamily.pretendard,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
    final buttons = [
      TextButton(
        onPressed: onQuiet,
        style: style(colors.text, colors.mutedSurface),
        child: Text(quiet),
      ),
      TextButton(
        onPressed: onMain,
        style: style(AppColors.white, AppColors.main),
        child: Text(main),
      ),
    ];
    return stacksForText(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: buttons.reversed.toList(),
          )
        : Row(
            spacing: 8,
            children: [for (final button in buttons) Expanded(child: button)],
          );
  }
}
