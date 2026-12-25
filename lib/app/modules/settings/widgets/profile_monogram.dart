import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// A brand-red disc with the member's initial; a neutral person when there is
/// no name, as for guests or a profile that has not loaded.
class ProfileMonogram extends StatelessWidget {
  const ProfileMonogram({super.key, this.name, this.size = 56});

  final String? name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmed = name?.trim();
    final initial = trimmed == null || trimmed.isEmpty
        ? null
        : trimmed.characters.first;
    // Proportions of the 56pt disc.
    final scale = size / 56;
    if (initial == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: context.colors.mutedSurface,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.person_rounded,
          size: 30 * scale,
          color: context.colors.disabled,
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE2655B), AppColors.main],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.main.withValues(alpha: .28),
            blurRadius: 14 * scale,
            offset: Offset(0, 6 * scale),
          ),
        ],
      ),
      child: ExcludeSemantics(
        child: Text(
          initial.toUpperCase(),
          // The disc is drawn at a fixed size, so its letter is too.
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: AppColors.white,
            fontSize: 22 * scale,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ),
    );
  }
}
