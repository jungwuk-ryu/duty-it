import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

enum DuitGlassStyle {
  regular,
  compact,

  /// Denser glass for the tab bar, which whole pages scroll beneath, so what
  /// passes under it does not compete with its labels.
  bar,
}

/// Shared glass material for chrome and the smaller controls over event posters.
class DuitGlass extends StatelessWidget {
  const DuitGlass({
    super.key,
    required this.child,
    this.radius = 28,
    this.showShadow = true,
    this.style = DuitGlassStyle.regular,
  });

  final Widget child;
  final double radius;
  final bool showShadow;
  final DuitGlassStyle style;

  /// Whether translucent chrome should use solid fills for the user's
  /// accessibility settings.
  static bool prefersOpaque(BuildContext context) {
    final media = MediaQuery.of(context);
    return DuoLayoutData.of(context).reduceTransparency ||
        media.highContrast ||
        media.disableAnimations ||
        media.accessibleNavigation;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final opaque = prefersOpaque(context);
    final shadows = !showShadow
        ? const <BoxShadow>[]
        : style == DuitGlassStyle.bar
        ? const [
            // Close under the bar, which floats over the page.
            BoxShadow(
              color: Color(0x59000000),
              blurRadius: 30,
              offset: Offset(0, 14),
              spreadRadius: -14,
            ),
          ]
        : [
            BoxShadow(
              color: dark ? const Color(0x52000000) : const Color(0x16000000),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ];
    if (opaque) {
      final fill = DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: dark ? context.colors.border : const Color(0xFFD9D9D9),
          ),
          boxShadow: shadows,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: child,
        ),
      );
      final visibility = LiquidGlassVisibility.of(context);
      return visibility == 1 ? fill : Opacity(opacity: visibility, child: fill);
    }

    final brightness = Theme.of(context).brightness;
    // Where the glass sits on iOS's clear-to-tinted scale, which also sets
    // its blur, and the wash it lays over what is behind it.
    final (tintAmount, tint) = switch (style) {
      DuitGlassStyle.bar => (
        .6,
        dark ? const Color(0xC8282A30) : const Color(0x99FFFFFF),
      ),
      _ => (.2, dark ? const Color(0xA8282A30) : const Color(0x10FFFFFF)),
    };
    final settings = LiquidGlassSettings.ios27Regular(
      brightness: brightness,
      tintAmount: tintAmount,
    );
    final appearance = LiquidGlassAppearance.ios27Regular(
      brightness: brightness,
      tint: tint,
    );
    final shape = LiquidRoundedSuperellipse(borderRadius: radius);

    if (style == DuitGlassStyle.compact) {
      // Repeated poster controls keep the same rim but omit backdrop blur
      // and color transfer, so each card adds no backdrop copy while scrolling.
      return FakeGlass(
        shape: shape,
        settings: const LiquidGlassSettings(frost: 0),
        appearance: LiquidGlassAppearance(
          tint: dark ? const Color(0xE8212329) : const Color(0xE8FFFFFF),
        ),
        shadows: shadows,
        child: child,
      );
    }

    final glass = LiquidGlass.withOwnLayer(
      shape: shape,
      settings: settings,
      appearance: appearance,
      shadows: shadows,
      child: child,
    );
    return _SharedCopy.isAround(context) ? glass : _copied(context, glass);
  }

  /// [glass] over a copy of what is behind it, no larger than it needs.
  static Widget _copied(BuildContext context, Widget glass) =>
      _RepaintWhileArriving(
        route: ModalRoute.of(context),
        child: LiquidGlassCapture(child: glass),
      );
}

/// Pieces of [DuitGlass] side by side, which share one copy of what is behind
/// them. Each copy has the phone read its screen back, and a bar of three
/// pieces would do so three times in every frame of a page that scrolls.
///
/// What lies behind the glass is to be painted before the group, not in it.
class DuitGlassGroup extends StatelessWidget {
  const DuitGlassGroup({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DuitGlass.prefersOpaque(context)
      ? child
      : DuitGlass._copied(context, _SharedCopy(child: child));
}

class _SharedCopy extends InheritedWidget {
  const _SharedCopy({required super.child});

  static bool isAround(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SharedCopy>() != null;

  @override
  bool updateShouldNotify(_SharedCopy oldWidget) => false;
}

/// Fades [DuitGlass] in and out, with what lies in it.
///
/// Under a [FadeTransition] glass turns gray: whatever is faded is drawn by
/// itself first, and glass in there finds nothing behind it to let through.
/// Where a whole page fades, its own background inside of the fade does.
class GlassFadeTransition extends AnimatedWidget {
  const GlassFadeTransition({
    super.key,
    required Animation<double> opacity,
    required this.child,
  }) : super(listenable: opacity);

  final Widget child;

  @override
  Widget build(BuildContext context) => LiquidGlassVisibility(
    visibility: (listenable as Animation<double>).value,
    child: child,
  );
}

/// Paints its child again as its route moves, while the child last painted
/// nothing.
///
/// A [LiquidGlassCapture] that is clipped away paints nothing, its child
/// included, and a route moves or uncovers its page without painting it
/// again. Glass that a route slides in from off the screen, such as an action
/// at the far edge of a page, or that a route's own clip uncovers as the page
/// grows out of a touch, such as a back button at the top of the page, would
/// otherwise stay blank until something else repainted it.
class _RepaintWhileArriving extends SingleChildRenderObjectWidget {
  const _RepaintWhileArriving({required this.route, required super.child});

  final ModalRoute<Object?>? route;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRepaintWhileArriving(route);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderRepaintWhileArriving renderObject,
  ) {
    renderObject.route = route;
  }
}

class _RenderRepaintWhileArriving extends RenderProxyBox {
  _RenderRepaintWhileArriving(this._route);

  ModalRoute<Object?>? _route;
  set route(ModalRoute<Object?>? value) {
    if (identical(value, _route)) return;
    if (attached) _follow(false);
    _route = value;
    if (attached) _follow(true);
  }

  /// Whether the child painted nothing the last time, clipped away by the
  /// screen's edge or by a clip above it.
  bool _blank = false;

  // Repaints only the glass, not the page around it.
  @override
  bool get isRepaintBoundary => true;

  /// Starts or stops following the route as it enters, leaves, or is covered.
  void _follow(bool follow) {
    for (final animation in [_route?.animation, _route?.secondaryAnimation]) {
      if (follow) {
        animation?.addListener(_moved);
      } else {
        animation?.removeListener(_moved);
      }
    }
  }

  void _moved() {
    if (_blank) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _follow(true);
  }

  @override
  void detach() {
    _follow(false);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    // The capture adds its layer whenever it paints, and paints nothing while
    // it's clipped away.
    _blank = layer?.firstChild == null;
  }
}
