import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/home_tab_button.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:flutter/material.dart';

/// The events tab's lists as tabs, like the bookmark tab's, pinned above the
/// list so the other one stays in sight while either is scrolled.
class HomeFeedTabs extends StatelessWidget {
  const HomeFeedTabs({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final HomeFeed selected;
  final ValueChanged<HomeFeed> onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => ColoredBox(
        color: context.colors.canvas,
        child: Padding(
          // The search below keeps its own space above it.
          padding: EdgeInsets.only(
            top: AdaptiveLayout.isWide(context, constraints.maxWidth) ? 12 : 18,
          ),
          child: Row(
            children: [
              for (final (index, feed) in HomeFeed.values.indexed) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(
                  child: HomeTabButton(
                    isSelected: feed == selected,
                    onTap: () => onSelected(feed),
                    title: feed.title,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
