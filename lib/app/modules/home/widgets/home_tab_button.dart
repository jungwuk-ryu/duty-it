import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

class HomeTabButton extends StatelessWidget {
  final bool isSelected;
  final VoidCallback onTap;
  final String title;

  const HomeTabButton({
    super.key,
    required this.isSelected,
    required this.onTap,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    const animationDuration = Duration(milliseconds: 150);

    // Read out as a tab: a button that says whether it is the one shown.
    return Semantics(
      button: true,
      selected: isSelected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: animationDuration,
          constraints: const BoxConstraints(minHeight: 38),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.main : context.colors.mutedSurface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Center(
            heightFactor: 1,
            child: Text(
              title,
              style: TextStyle(
                color: isSelected
                    ? AppColors.white
                    : context.colors.secondaryText,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
