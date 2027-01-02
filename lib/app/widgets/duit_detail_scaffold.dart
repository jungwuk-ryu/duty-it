import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/duit_scroll_edge_blur.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// Shared detail chrome, with actions moved to Duo's hardware-side rail.
class DuitDetailScaffold extends StatelessWidget {
  const DuitDetailScaffold({
    super.key,
    required this.title,
    this.actions,
    required this.onBack,
    required this.body,
    this.bottomNavigationBar,
    this.extendBodyBehindAppBar = false,
  });

  final Widget title;
  final Widget? actions;
  final VoidCallback onBack;
  final Widget body;
  final Widget? bottomNavigationBar;

  /// Lets the body scroll under a progressively blurred app bar. The body
  /// receives the bar's height as top padding and must apply it.
  final bool extendBodyBehindAppBar;

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final edge = layout.verticalBarEdge;
    final media = MediaQuery.of(context);
    const actionExtent = DuitAppBarActions.extent;
    const toolbarHeight = actionExtent + 16;
    final sideInset = (layout.sideBarWidth(media) - actionExtent) / 2;
    final barBottom = media.padding.top + toolbarHeight;
    final bodyTop = extendBodyBehindAppBar ? 0.0 : barBottom;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      extendBodyBehindAppBar: extendBodyBehindAppBar,
      appBar: AppBar(
        backgroundColor: extendBodyBehindAppBar
            ? Colors.transparent
            : context.colors.canvas,
        flexibleSpace: extendBodyBehindAppBar
            // Down to the foot of the title, which could not be read over
            // what scrolls under it.
            ? const DuitScrollEdgeBlur(fadeExtent: 20)
            : null,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: toolbarHeight,
        leadingWidth: actionExtent + 32,
        centerTitle: true,
        titleSpacing: 0,
        leading: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: DuitAppBarActions(
            children: [
              IconButton(
                tooltip: '뒤로 가기',
                icon: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: context.colors.text,
                  size: 22,
                ),
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(
                    DuitAppBarActions.buttonExtent,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onBack,
              ),
            ],
          ),
        ),
        title: DefaultTextStyle.merge(
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: context.colors.text,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
          child: title,
        ),
        actions: [
          if (actions != null && edge == null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: DuitAppBarActions(children: [actions!]),
            )
          else
            const SizedBox(width: actionExtent + 32),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          body,
          if (actions != null && edge != null)
            Positioned(
              left: edge == 'left' ? sideInset : null,
              right: edge == 'right' ? sideInset : null,
              top:
                  math.max(barBottom, layout.sideControlsTop(media)) -
                  bodyTop +
                  8,
              width: actionExtent,
              height: actionExtent,
              child: DuitAppBarActions(vertical: true, children: [actions!]),
            ),
        ],
      ),
      bottomNavigationBar: bottomNavigationBar,
    );
  }
}
