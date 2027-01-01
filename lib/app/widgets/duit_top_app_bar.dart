import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/app_asset_icon.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duit_scroll_edge_blur.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

class DuitTopAppBar extends StatelessWidget {
  static const height = DuitAppBarActions.extent + 8;
  final bool showNotifications;
  final bool hasNewNotification;
  final VoidCallback onNotificationsTap;
  final VoidCallback onMenuTap;
  final bool actionsOnly;

  /// The place within the app, after its name.
  final String? section;

  /// Something to tell between the name and the buttons.
  final Widget? middle;

  const DuitTopAppBar({
    super.key,
    required this.showNotifications,
    required this.hasNewNotification,
    required this.onNotificationsTap,
    required this.onMenuTap,
    this.actionsOnly = false,
    this.section,
    this.middle,
  });

  @override
  Widget build(BuildContext context) {
    final actions = DuitAppBarActions(
      vertical: actionsOnly,
      children: [
        if (showNotifications)
          _button(
            '알림',
            onNotificationsTap,
            Assets.icons.bell.path,
            14,
            18,
            showBadge: hasNewNotification,
          ),
        _button('메뉴', onMenuTap, Assets.icons.hamburger.path, 18, 14),
      ],
    );
    if (actionsOnly) return actions;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: DuitAppBarActions.extent,
        child: NavigationToolbar(
          middleSpacing: 10,
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(Assets.icons.logo.path, width: 16, height: 16),
              const SizedBox(width: 7),
              // As large as the bar has room for.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.8,
                child: _name(context),
              ),
            ],
          ),
          // In the middle of the screen, as far as the name lets it.
          middle: AnimatedSwitcher(
            duration: DuoMotion.durationOf(context) ~/ 2,
            child: KeyedSubtree(
              key: ValueKey(middle == null),
              child: middle ?? const SizedBox.shrink(),
            ),
          ),
          trailing: DuoLayoutData.of(context).verticalBarEdge == null
              ? actions
              : null,
        ),
      ),
    );
  }

  Widget _name(BuildContext context) => Text.rich(
    TextSpan(
      text: '듀잇',
      children: [
        if (section case final section?)
          TextSpan(
            text: ' $section',
            style: TextStyle(
              color: context.colors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    ),
    style: TextStyle(
      color: context.colors.text,
      fontSize: 18,
      fontWeight: FontWeight.w700,
      height: 1.60,
    ),
  );

  Widget _button(
    String label,
    VoidCallback onTap,
    String asset,
    double width,
    double height, {
    bool showBadge = false,
  }) => Semantics(
    label: label,
    button: true,
    child: Tooltip(
      message: label,
      // An iPhone would read the name twice.
      excludeFromSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: SizedBox.square(
          dimension: DuitAppBarActions.buttonExtent,
          child: Center(
            child: Badge(
              isLabelVisible: showBadge,
              smallSize: 5,
              backgroundColor: AppColors.main,
              child: AppAssetIcon(asset: asset, width: width, height: height),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Keeps a tab's [DuitTopAppBar] at the top of its list, from the screen
/// edge down, while the list scrolls on under it. Once content is under the
/// bar, it takes the soft blur detail pages use, at full strength through the
/// bar so its controls stay clear, fading out just below it.
class DuitTopAppBarSliver extends StatelessWidget {
  const DuitTopAppBarSliver({super.key, required this.child});

  /// The tab's bar, such as a [DuitTopAppBar].
  final Widget child;

  /// How far down the screen the bar reaches, status bar included.
  static double extentOf(BuildContext context) =>
      MediaQuery.paddingOf(context).top + DuitTopAppBar.height;

  @override
  Widget build(BuildContext context) => SliverPersistentHeader(
    pinned: true,
    delegate: _TopAppBarDelegate(
      statusBar: MediaQuery.paddingOf(context).top,
      child: child,
    ),
  );
}

class _TopAppBarDelegate extends SliverPersistentHeaderDelegate {
  const _TopAppBarDelegate({required this.statusBar, required this.child});

  final double statusBar;
  final Widget child;

  /// How far content scrolls under the bar before its blur is fully in.
  static const double _blurIn = 32;

  /// How far below the bar its blur fades out.
  static const double _fadeExtent = 32;

  @override
  double get minExtent => statusBar + DuitTopAppBar.height;

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // At the top of the list nothing is under the bar, and the blur reaching
    // below it would only soften the page's title.
    final blur = (shrinkOffset / _blurIn).clamp(0.0, 1.0);
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        if (blur > 0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            bottom: -_fadeExtent,
            child: Opacity(
              opacity: blur,
              child: const DuitScrollEdgeBlur(fadeExtent: _fadeExtent),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, statusBar, 16, 0),
          child: child,
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(_TopAppBarDelegate oldDelegate) =>
      statusBar != oldDelegate.statusBar || child != oldDelegate.child;
}

/// Shared glass chrome for the home controls and route-specific actions.
class DuitAppBarActions extends StatelessWidget {
  static const buttonExtent = 48.0;
  static const extent = buttonExtent + 4;
  const DuitAppBarActions({
    super.key,
    required this.children,
    this.vertical = false,
  });

  final List<Widget> children;
  final bool vertical;

  @override
  Widget build(BuildContext context) => DuitGlass(
    showShadow: vertical,
    child: Padding(
      padding: const EdgeInsets.all(2),
      child: vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: children)
          : Row(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}
