import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// A button on a snack bar, such as undo or settings.
class SnackAction extends StatelessWidget {
  const SnackAction({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      // The snack bar is dark in either theme.
      foregroundColor: AppPalette.dark.accent,
      // A button's own style replaces the theme's font.
      textStyle: const TextStyle(
        fontFamily: FontFamily.pretendard,
        fontSize: 15,
        fontWeight: FontWeight.w800,
      ),
    ),
    child: Text(label),
  );
}
