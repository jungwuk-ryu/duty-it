import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fails where [DuitGlass] on screen is faded with nothing behind it, which
/// turns it gray: what is partly transparent is drawn by itself first, and
/// glass in there has only what is in there to let through.
void expectNoGrayGlass(WidgetTester tester) {
  for (final glass in find.byType(DuitGlass).evaluate()) {
    var hasGround = false;
    glass.visitAncestorElements((element) {
      switch (element.widget) {
        case ColoredBox(:final color) when color.a == 1:
          hasGround = true;
        case Material(type: MaterialType.canvas, :final color?)
            when color.a == 1:
          hasGround = true;
        case Opacity() || FadeTransition():
          final alpha = switch (element.findRenderObject()) {
            RenderOpacity(:final opacity) => opacity,
            RenderAnimatedOpacity(:final opacity) => opacity.value,
            _ => 1.0,
          };
          if (alpha > 0 && alpha < 1) {
            fail('Glass is faded without a background: $element');
          }
      }
      return !hasGround;
    });
  }
}
