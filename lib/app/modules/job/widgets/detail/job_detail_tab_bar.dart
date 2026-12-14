import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/duit_scroll_edge_blur.dart';
import 'package:flutter/material.dart';

/// The page's section tabs. It has no surface of its own: it sits on the page
/// and, pinned, on the header material behind the app bar.
class JobDetailTabBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const JobDetailTabBar({
    super.key,
    required this.selectedIndex,
    required this.onTap,
  });

  static const tabs = ['모집요강', '근무조건', '우대사항', '복리후생'];
  static const double _height = 48;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(tabs.length, (index) {
        final isSelected = selectedIndex == index;
        return Expanded(
          child: Semantics(
            button: true,
            selected: isSelected,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(index),
              child: SizedBox(
                height: _height,
                child: Center(
                  // The marker spans the label rather than the whole tab.
                  child: IntrinsicWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Center(
                            child: Text(
                              tabs[index],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isSelected
                                    ? context.colors.text
                                    : context.colors.icon,
                                fontSize: 14,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                height: 1.20,
                              ),
                            ),
                          ),
                        ),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          height: 3,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? context.colors.accent
                                : AppColors.transparent,
                            borderRadius: BorderRadius.circular(1.5),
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
      }),
    );
  }
}

/// The section tabs as a sliver, pinned just below the app bar.
class JobDetailTabHeader extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const JobDetailTabHeader({
    super.key,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        // The tabs pin below the app bar's inset, so content first scrolls
        // under them as overlap, while their own place is still on screen,
        // and only then as scroll offset. A header's shrink offset counts
        // just the latter, and would leave content sharp under the tabs for
        // the app bar's height.
        final scrolledUnder = math.max(
          0.0,
          constraints.overlap + constraints.scrollOffset,
        );
        return SliverPersistentHeader(
          pinned: true,
          delegate: JobDetailTabHeaderDelegate(
            selectedIndex: selectedIndex,
            onTap: onTap,
            materialOpacity: JobDetailTabHeaderDelegate.materialOpacityFor(
              scrolledUnder,
            ),
          ),
        );
      },
    );
  }
}

class JobDetailTabHeaderDelegate extends SliverPersistentHeaderDelegate {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  /// How far the header material is in, from 0 with the tabs on the page to
  /// 1 once content has scrolled [_pinFade] under them.
  final double materialOpacity;

  const JobDetailTabHeaderDelegate({
    required this.selectedIndex,
    required this.onTap,
    required this.materialOpacity,
  });

  @override
  double get minExtent => JobDetailTabBar._height;

  @override
  double get maxExtent => JobDetailTabBar._height;

  /// How far content scrolls under the pinned tabs before their material is
  /// fully in.
  static const double _pinFade = 32;

  /// How far below the tabs the material fades out.
  static const double _fadeExtent = 32;

  /// How far below the app bar the pinned tabs and their fade reach, over
  /// the content.
  static const double coveredExtent = JobDetailTabBar._height + _fadeExtent;

  /// The material's strength once content has scrolled [scrolledUnder] under
  /// the pinned tabs.
  static double materialOpacityFor(double scrolledUnder) =>
      (scrolledUnder / _pinFade).clamp(0.0, 1.0);

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // Neither argument says how far content is under the pinned tabs:
    // [JobDetailTabHeader] measures that and passes [materialOpacity].
    // The page reserves the status bar and the app bar as top padding, and
    // pins the tabs just below them.
    final chromeExtent = MediaQuery.paddingOf(context).top;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Pinned, the tabs and the app bar above them share one material,
        // reaching from the screen edge to just below the tabs, so content
        // never shows sharp between them.
        if (materialOpacity > 0)
          Positioned(
            top: -chromeExtent,
            left: 0,
            right: 0,
            bottom: -_fadeExtent,
            child: Opacity(
              opacity: materialOpacity,
              child: const DuitScrollEdgeBlur(fadeExtent: _fadeExtent),
            ),
          ),
        Positioned.fill(
          child: JobDetailTabBar(selectedIndex: selectedIndex, onTap: onTap),
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant JobDetailTabHeaderDelegate oldDelegate) {
    return selectedIndex != oldDelegate.selectedIndex ||
        onTap != oldDelegate.onTap ||
        materialOpacity != oldDelegate.materialOpacity;
  }
}
