import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// A detail page's bookmark beside the way to act on it, such as applying.
class DetailActionBar extends StatelessWidget {
  const DetailActionBar({
    super.key,
    required this.isBookmarked,
    required this.onBookmarkTap,
    required this.label,
    required this.onPressed,
    this.icon = Icons.open_in_new_rounded,
  });

  final bool isBookmarked;

  /// Null while a bookmark change is on its way.
  final VoidCallback? onBookmarkTap;
  final String label;

  /// Null when there is nothing to act on yet.
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        OutlinedButton(
          onPressed: onBookmarkTap,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(50, 48),
            padding: EdgeInsets.zero,
            side: BorderSide(color: context.colors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Icon(
            isBookmarked
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            semanticLabel: isBookmarked ? '북마크 해제' : '북마크 저장',
            color: isBookmarked
                ? context.colors.accent
                : context.colors.secondaryText,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.main,
              foregroundColor: AppColors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: Icon(icon, size: 18),
            label: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
