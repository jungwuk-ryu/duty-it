import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// An action that stays on, such as a bookmark or an alert, under a page's
/// title: a quiet outline while off, and filled in while on.
class ToggleActionButton extends StatelessWidget {
  const ToggleActionButton({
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
      enabled: !busy,
      toggled: on,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        constraints: const BoxConstraints(minHeight: 50),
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
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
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
                            IconPop(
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
      ),
    );
  }
}

/// Swaps an icon with a spring when it turns on, and quietly when off.
class IconPop extends StatelessWidget {
  const IconPop({super.key, required this.on, required this.child});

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
