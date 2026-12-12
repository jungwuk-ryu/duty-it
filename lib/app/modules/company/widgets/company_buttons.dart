import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The bookmark of a company in a row: an outline that fills in the brand
/// color, with a small pop, when it is saved.
class CompanyBookmarkIconButton extends StatelessWidget {
  const CompanyBookmarkIconButton({
    super.key,
    required this.company,
    this.offerAlert = true,
  });

  final Company company;
  final bool offerAlert;

  @override
  Widget build(BuildContext context) {
    final service = CompanyService.ensureRegistered();
    return Obx(() {
      final saved = service.isBookmarked(company);
      return IconButton(
        tooltip: saved ? '회사 북마크 해제' : '회사 북마크',
        onPressed: () =>
            unawaited(service.toggleBookmark(company, offerAlert: offerAlert)),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(44),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: _Pop(
          on: saved,
          child: Icon(
            saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
            key: ValueKey(saved),
            size: 24,
            color: saved ? context.colors.accent : context.colors.muted,
          ),
        ),
      );
    });
  }
}

/// One of the two actions under a company's name: a quiet outline while
/// off, and filled in while on.
class CompanyActionButton extends StatelessWidget {
  const CompanyActionButton({
    super.key,
    required this.on,
    required this.busy,
    required this.icon,
    required this.onIcon,
    required this.label,
    required this.onLabel,
    required this.onTap,
    this.strong = false,
  });

  final bool on;
  final bool busy;
  final IconData icon;
  final IconData onIcon;
  final String label;
  final String onLabel;
  final VoidCallback onTap;

  /// Fills in the brand color while on, for the action that matters most.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final background = on
        ? (strong ? colors.accent : colors.accentSurface)
        : colors.surface;
    final foreground = on
        ? (strong ? colors.canvas : colors.accent)
        : colors.text;
    return Semantics(
      button: true,
      toggled: on,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: 50,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: on ? background : colors.border,
            width: 1.2,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: busy ? null : onTap,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: busy
                    ? SizedBox.square(
                        key: const ValueKey('busy'),
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: foreground,
                        ),
                      )
                    : Row(
                        key: ValueKey(on),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _Pop(
                            on: on,
                            child: Icon(
                              on ? onIcon : icon,
                              key: ValueKey(on),
                              size: 20,
                              color: foreground,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              on ? onLabel : label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: foreground,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Swaps an icon with a spring when it turns on, and quietly when off.
class _Pop extends StatelessWidget {
  const _Pop({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: on ? Curves.elasticOut : Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween<double>(begin: .6, end: 1).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: child,
    );
  }
}
