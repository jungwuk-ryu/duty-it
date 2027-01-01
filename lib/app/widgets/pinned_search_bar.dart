import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:flutter/material.dart';

/// A sliver with the field to search a list by, which stays in reach while the
/// list scrolls under it.
class PinnedSearchBar extends StatelessWidget {
  const PinnedSearchBar({
    super.key,
    required this.controller,
    required this.hintText,
  });

  final TextEditingController controller;
  final String hintText;

  @override
  Widget build(BuildContext context) => SliverPersistentHeader(
    pinned: true,
    delegate: _Header(
      search: HomeSearchBar(
        controller: controller,
        hintText: hintText,
        filled: true,
      ),
      background: context.colors.canvas,
      // The search bar grows with the text size.
      extent: MediaQuery.textScalerOf(context).scale(16) * 1.4 + 16 + 20,
    ),
  );
}

class _Header extends SliverPersistentHeaderDelegate {
  const _Header({
    required this.search,
    required this.background,
    required this.extent,
  });

  final Widget search;
  final Color background;
  final double extent;

  @override
  double get minExtent => extent < 68 ? 68 : extent;

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => ColoredBox(
    color: background,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Align(alignment: Alignment.topCenter, child: search),
    ),
  );

  @override
  bool shouldRebuild(_Header oldDelegate) =>
      oldDelegate.background != background || oldDelegate.extent != extent;
}
