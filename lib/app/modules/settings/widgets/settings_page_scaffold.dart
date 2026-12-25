import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// The shell of the settings pages: cards on a faint brand glow that scroll
/// under the blurred bar, as on the event and job pages.
class SettingsPageScaffold extends StatelessWidget {
  const SettingsPageScaffold({
    super.key,
    required this.title,
    required this.children,
    this.footer,
    this.onRefresh,
  });

  final String title;
  final List<Widget> children;

  /// Sits at the bottom of a short page; on a long one (large text,
  /// landscape) it scrolls in after the [children].
  final Widget? footer;

  /// Adds pull to refresh.
  final RefreshCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    return DuitDetailScaffold(
      title: Text(title),
      onBack: AppUtils.back,
      extendBodyBehindAppBar: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _AmbientGlow(),
          DisplayFeatureSubScreen(
            child: SafeArea(
              top: false,
              minimum: EdgeInsets.only(
                left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
                right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
              ),
              child: AdaptiveContent(
                maxWidth: 720,
                avoidFold: false,
                child: Builder(
                  // Below the Scaffold, the top padding includes the bar.
                  builder: (context) => _content(MediaQuery.paddingOf(context)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(EdgeInsets inset) {
    final footer = this.footer;
    final scrollView = CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            inset.top + 8,
            16,
            footer == null ? 32 : 0,
          ),
          sliver: SliverList.list(children: children),
        ),
        if (footer != null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 48, 20, 20),
                child: footer,
              ),
            ),
          ),
      ],
    );
    final onRefresh = this.onRefresh;
    if (onRefresh == null) return scrollView;
    return RefreshIndicator(
      // Pull out from under the bar, not from behind it.
      edgeOffset: inset.top,
      onRefresh: onRefresh,
      child: scrollView,
    );
  }
}

/// A faint brand-red light from the top corner that lifts the page off a
/// flat white, and shows through the blurred bar.
class _AmbientGlow extends StatelessWidget {
  const _AmbientGlow();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.colors.accent;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(1.1, -1.15),
            radius: 1.25,
            colors: [
              accent.withValues(alpha: dark ? .16 : .11),
              accent.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}
