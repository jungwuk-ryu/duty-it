import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/paper_cell.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The scenes the calendar can be laid on, the one of the month first.
class SceneChoices extends StatelessWidget {
  const SceneChoices(this.decor, {super.key, required this.isNight});

  final DecorController decor;
  final bool isNight;

  @override
  Widget build(BuildContext context) => Obx(_choices);

  Widget _choices() {
    final chosen = decor.decor.paper;
    final month = decor.month.month;
    Widget scene(PixelScene scene) => PaperCell(
      name: scene.label,
      spoken: '${scene.label}, ${scene.month}월 풍경',
      isOn: chosen == scene,
      onTap: () => decor.putPaper(scene),
      width: 108,
      picture: _ScenePicture(scene, isNight: isNight),
    );
    const every = SceneOfTheMonth();
    return TrayChoices(
      label: '움직이는 픽셀 속지',
      perRow: 3,
      children: [
        NoPaperCell(decor),
        scene(PixelScene.of(month)),
        PaperCell(
          name: every.label,
          spoken: '${every.label}, 그달의 풍경이 깔려요',
          isOn: chosen is SceneOfTheMonth,
          onTap: () => decor.putPaper(every),
          width: 108,
          picture: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (each, focus) in const [
                (PixelScene.bloom, .09),
                (PixelScene.sea, .88),
                (PixelScene.maple, .97),
                (PixelScene.snow, .51),
              ])
                Expanded(
                  child: _ScenePicture(each, isNight: isNight, focus: focus),
                ),
            ],
          ),
        ),
        for (var next = 1; next < 12; next++)
          scene(PixelScene.of((month - 1 + next) % 12 + 1)),
      ],
    );
  }
}

/// The page as it is.
class NoPaperCell extends StatelessWidget {
  const NoPaperCell(this.decor, {super.key});

  final DecorController decor;

  @override
  Widget build(BuildContext context) => PaperCell(
    name: '기본',
    spoken: '기본, 속지 없음',
    isOn: decor.decor.paper == null,
    onTap: () => decor.putPaper(null),
    picture: ColoredBox(color: context.colors.canvas),
  );
}

/// The ground of a scene under its sky, cut to the part worth looking at.
class _ScenePicture extends StatelessWidget {
  const _ScenePicture(this.scene, {required this.isNight, this.focus});

  final PixelScene scene;
  final bool isNight;

  /// From left to right, where it is not the scene's own.
  final double? focus;

  @override
  Widget build(BuildContext context) {
    final sky = scene.skyAt(isNight: isNight);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky.low, sky.horizon],
        ),
      ),
      child: Image.asset(
        scene.stillGround(isNight: isNight),
        fit: BoxFit.cover,
        alignment: Alignment((focus ?? scene.focus) * 2 - 1, 1),
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      ),
    );
  }
}
