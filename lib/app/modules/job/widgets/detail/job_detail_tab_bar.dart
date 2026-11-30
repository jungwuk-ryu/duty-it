import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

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
    return Container(
      color: context.colors.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.colors.border)),
        ),
        child: Row(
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
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Text(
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
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            height: 4,
                            color: isSelected
                                ? context.colors.accent
                                : AppColors.transparent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class JobDetailTabHeaderDelegate extends SliverPersistentHeaderDelegate {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const JobDetailTabHeaderDelegate({
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  double get minExtent => JobDetailTabBar._height;

  @override
  double get maxExtent => JobDetailTabBar._height;

  static const double _fadeHeight = 32;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // Pinned under a translucent app bar, content that has passed the tabs
    // shows above them. Fade it into the tabs instead of a sharp strip.
    final fade = (shrinkOffset / _fadeHeight).clamp(0.0, 1.0);
    final color = context.colors.surface;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: maxExtent,
          height: _fadeHeight,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    color.withValues(alpha: 0),
                    color.withValues(alpha: color.a * fade),
                  ],
                ),
              ),
            ),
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
        onTap != oldDelegate.onTap;
  }
}
