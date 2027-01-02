import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

/// A full-screen [menu] that fades in over its blurred, dimmed [child].
///
/// It opens from the trailing edge, by [DuitSidebarState.open] or an edge
/// swipe, and closes by a tap outside the menu's items, a swipe back toward
/// that edge, the back button or Escape.
class DuitSidebar extends StatefulWidget {
  const DuitSidebar({
    super.key,
    required this.menu,
    required this.child,
    this.label = '메뉴',
    this.dismissLabel = '메뉴 닫기',
  });

  final Widget menu;
  final Widget child;
  final String label;
  final String dismissLabel;

  static DuitSidebarState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<DuitSidebarState>();

  @override
  State<DuitSidebar> createState() => DuitSidebarState();
}

class DuitSidebarState extends State<DuitSidebar>
    with SingleTickerProviderStateMixin {
  static const _edgeDragWidth = 20.0;
  static const _maxDragExtent = 320.0;
  static const _minFlingVelocity = 365.0;
  static const _maxBlurSigma = 28.0;
  static const _menuTravel = 32.0;

  late final AnimationController _controller = AnimationController(vsync: this)
    ..addStatusListener((_) => setState(() {}));
  bool _dragging = false;

  /// Whether the menu shows, including while it opens or closes.
  bool get isOpen => !_controller.isDismissed;

  bool get _visible => isOpen || _dragging;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = DuoMotion.durationOf(context);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void open() {
    if (_controller.value < 1) {
      _controller.animateTo(1, curve: Curves.easeOutCubic);
    }
  }

  void close() {
    if (_controller.value > 0) {
      _controller.animateBack(0, curve: Curves.easeOutCubic);
    }
  }

  // Leftward drags open the menu in left-to-right layouts.
  double get _openingSign =>
      Directionality.of(context) == TextDirection.rtl ? 1 : -1;

  double get _dragExtent =>
      math.min((context.size?.width ?? _maxDragExtent) * .8, _maxDragExtent);

  void _onDragStart(DragStartDetails details) {
    _controller.stop();
    setState(() => _dragging = true);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _controller.value +=
        _openingSign * (details.primaryDelta ?? 0) / _dragExtent;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = _openingSign * (details.primaryVelocity ?? 0);
    _settle(
      velocity.abs() >= _minFlingVelocity
          ? velocity > 0
          : _controller.value >= .5,
    );
  }

  void _onDragCancel() => _settle(_controller.value >= .5);

  void _settle(bool opened) {
    setState(() => _dragging = false);
    opened ? open() : close();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final visible = _visible;
    return PopScope(
      canPop: !visible,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            key: const ValueKey('content'),
            excluding: visible,
            // What moves behind the blur would have all of it blurred anew
            // at every step.
            child: TickerMode(enabled: !visible, child: widget.child),
          ),
          if (visible)
            KeyedSubtree(key: const ValueKey('menu'), child: _overlay(context)),
          // Stays mounted across the open state so a drag from the edge keeps
          // its recognizer when the menu starts to show underneath it.
          PositionedDirectional(
            key: const ValueKey('edge'),
            top: 0,
            bottom: 0,
            end: 0,
            width: math.max(
              _edgeDragWidth,
              rtl ? media.padding.left : media.padding.right,
            ),
            child: _dragDetector(behavior: HitTestBehavior.translucent),
          ),
        ],
      ),
    );
  }

  Widget _dragDetector({required HitTestBehavior behavior, Widget? child}) =>
      GestureDetector(
        behavior: behavior,
        excludeFromSemantics: true,
        onTap: behavior == HitTestBehavior.opaque ? close : null,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        onHorizontalDragCancel: _onDragCancel,
        child: child,
      );

  Widget _overlay(BuildContext context) {
    final opaque = DuitGlass.prefersOpaque(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = context.colors.canvas;
    final tintAlpha = opaque ? 1.0 : (dark ? .58 : .7);
    final travel =
        _menuTravel *
        (Directionality.of(context) == TextDirection.rtl ? -1 : 1);
    return BlockSemantics(
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: widget.label,
        onDismiss: close,
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
          child: FocusScope(
            autofocus: true,
            // Taps between or beside the items dismiss the menu; the items'
            // own taps win over this one.
            child: _dragDetector(
              behavior: HitTestBehavior.opaque,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final t = _controller.value;
                      final scrim = ColoredBox(
                        color: tint.withValues(alpha: tintAlpha * t),
                      );
                      if (opaque || t == 0) return scrim;
                      final sigma = _maxBlurSigma * t;
                      return ClipRect(
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(
                            sigmaX: sigma,
                            sigmaY: sigma,
                          ),
                          child: scrim,
                        ),
                      );
                    },
                  ),
                  Semantics(
                    sortKey: const OrdinalSortKey(1),
                    label: widget.dismissLabel,
                    button: true,
                    onTap: close,
                    child: const SizedBox.expand(),
                  ),
                  Semantics(
                    sortKey: const OrdinalSortKey(0),
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, menu) {
                        // The menu trails the backdrop so it lands on a
                        // blurred surface rather than sharp content.
                        final t = Curves.easeOut.transform(
                          ((_controller.value - .25) / .75).clamp(0.0, 1.0),
                        );
                        return Opacity(
                          opacity: t,
                          child: Transform.translate(
                            offset: Offset(travel * (1 - t), 0),
                            child: menu,
                          ),
                        );
                      },
                      // The menu sits above the Scaffold, so it needs its
                      // own Material for text styles and ink.
                      child: Material(
                        type: MaterialType.transparency,
                        child: widget.menu,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
