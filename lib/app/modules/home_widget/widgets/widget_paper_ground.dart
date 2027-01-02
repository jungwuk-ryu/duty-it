import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/modules/decor/models/paper_look.dart';
import 'package:duty_it/app/modules/decor/widgets/paper_ground.dart';
import 'package:duty_it/app/services/home_widget/widget_paper.dart';
import 'package:flutter/material.dart';

/// The paper of the calendar behind a widget, as both phones draw it: nothing
/// moves, and a scene has no more of its ground than there is room for.
class WidgetPaperGround extends StatelessWidget {
  const WidgetPaperGround(this.look, {super.key, this.ground});

  final PaperLook look;
  final WidgetGround? ground;

  @override
  Widget build(BuildContext context) {
    final isNight = look.inks.isNight;
    final scene = look.scene;
    if (look.paper case final paper?) {
      return CustomPaint(painter: PaperPainter(paper, isNight: isNight));
    }
    if (scene == null) {
      final (:ground, :pattern) = StickerBag.groundAt(isNight: isNight);
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [ground, pattern],
          ),
        ),
      );
    }
    final SceneSky(:top, :low, :horizon) = scene.skyAt(isNight: isNight);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, low, horizon],
        ),
      ),
      child: switch (ground) {
        final ground? => LayoutBuilder(
          builder: (context, constraints) =>
              _ground(scene, ground, constraints.maxWidth, isNight: isNight),
        ),
        null => null,
      },
    );
  }

  static Widget _ground(
    PixelScene scene,
    WidgetGround ground,
    double width, {
    required bool isNight,
  }) {
    final dot = WidgetGround.dotFor(width);
    // 콩이 stands on the edge where not all of it shows.
    final below = ground == WidgetGround.whole ? 0 : scene.underfoot;
    const height = PixelScene.groundHeight;
    double at(double dots) => (below + dots) / height;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned(
          left: (width - PixelScene.width * dot) / 2,
          bottom: -below * dot,
          width: PixelScene.width * dot,
          height: height * dot,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: const [Color(0xFF000000), Color(0x00000000)],
              stops: [at(ground.solid), at(ground.gone)],
            ).createShader(bounds),
            child: Image.asset(
              scene.stillGround(isNight: isNight),
              fit: BoxFit.fill,
              filterQuality: FilterQuality.none,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ],
    );
  }
}
