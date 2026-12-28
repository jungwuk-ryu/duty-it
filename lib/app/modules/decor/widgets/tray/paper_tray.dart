import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/paper_ground.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What the calendar is laid on: a scene that moves, or paper.
class PaperTray extends StatelessWidget {
  const PaperTray(this.decor, {super.key});

  final DecorController decor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Obx(() {
      final shown = decor.showsScenes;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(trayMargin, 2, trayMargin, 8),
            child: AppSegmentedControl(
              isCompact: true,
              segments: const [
                AppSegment(value: true, label: '움직이는 픽셀'),
                AppSegment(value: false, label: '종이 속지'),
              ],
              selected: shown,
              onSelected: (value) => decor.showsScenes = value,
            ),
          ),
          if (shown)
            _Scenes(decor, isNight: decor.decor.isNight(isDark: isDark))
          else
            _Papers(decor, isNight: isDark),
        ],
      );
    });
  }
}

class _Scenes extends StatelessWidget {
  const _Scenes(this.decor, {required this.isNight});

  final DecorController decor;
  final bool isNight;

  @override
  Widget build(BuildContext context) {
    final chosen = decor.decor.paper;
    final month = decor.month.month;
    Widget scene(PixelScene scene) => _PaperCell(
      name: scene.label,
      spoken: '${scene.label}, ${scene.month}월 풍경',
      isOn: chosen == scene,
      onTap: () => decor.putPaper(scene),
      width: 108,
      picture: _ScenePicture(scene, isNight: isNight),
    );
    const every = SceneOfTheMonth();
    final light = AppSegmentedControl<bool?>(
      isCompact: true,
      segments: const [
        AppSegment(value: null, label: '자동', semanticLabel: '풍경의 시간, 자동'),
        AppSegment(value: false, label: '낮', semanticLabel: '풍경의 시간, 낮'),
        AppSegment(value: true, label: '밤', semanticLabel: '풍경의 시간, 밤'),
      ],
      selected: decor.decor.isAlwaysNight,
      onSelected: decor.book.setAlwaysNight,
    );
    final motion = _MotionSwitch(
      isOn: decor.book.scenesMove.value,
      onTap: () => decor.book.saveScenesMove(!decor.book.scenesMove.value),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        TrayRow(
          label: '움직이는 픽셀 속지',
          children: [
            _NoPaper(decor),
            scene(PixelScene.of(month)),
            _PaperCell(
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
                      child: _ScenePicture(
                        each,
                        isNight: isNight,
                        focus: focus,
                      ),
                    ),
                ],
              ),
            ),
            for (var next = 1; next < 12; next++)
              scene(PixelScene.of((month - 1 + next) % 12 + 1)),
          ],
        ),
        if (stacksForText(context)) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: trayMargin),
            child: light,
          ),
          TrayLine(children: [const Spacer(), motion]),
        ] else
          TrayLine(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 218),
                    child: light,
                  ),
                ),
              ),
              motion,
            ],
          ),
      ],
    );
  }
}

class _Papers extends StatelessWidget {
  const _Papers(this.decor, {required this.isNight});

  final DecorController decor;
  final bool isNight;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      TrayRow(
        label: '종이 속지',
        children: [
          _NoPaper(decor),
          for (final paper in PlainPaper.values)
            _PaperCell(
              name: paper.label,
              isOn: decor.decor.paper == paper,
              onTap: () => decor.putPaper(paper),
              picture: CustomPaint(
                painter: PaperPainter(paper, isNight: isNight),
              ),
            ),
        ],
      ),
      TrayLine(
        children: [
          Expanded(
            child: TrayNote(
              '어느 속지를 골라도 '
              '${decor.isNurse ? '근무 색은 그대로고, 글자도' : '날짜와 일정이'} 잘 보여요.',
            ),
          ),
        ],
      ),
    ],
  );
}

/// The page as it is.
class _NoPaper extends StatelessWidget {
  const _NoPaper(this.decor);

  final DecorController decor;

  @override
  Widget build(BuildContext context) => _PaperCell(
    name: '기본',
    spoken: '기본, 속지 없음',
    isOn: decor.decor.paper == null,
    onTap: () => decor.putPaper(null),
    picture: ColoredBox(color: context.colors.canvas),
  );
}

/// A paper to choose, with a piece of it to look at.
class _PaperCell extends StatelessWidget {
  const _PaperCell({
    required this.name,
    this.spoken,
    required this.isOn,
    required this.onTap,
    this.width = 62,
    required this.picture,
  });

  final String name;
  final String? spoken;
  final bool isOn;
  final VoidCallback onTap;
  final double width;
  final Widget picture;

  @override
  Widget build(BuildContext context) {
    final isWide = width > 80;
    final radius = BorderRadius.circular(isWide ? 11 : 9);
    return TrayCell(
      label: spoken ?? name,
      isOn: isOn,
      onTap: onTap,
      width: width,
      height: 82,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
        child: Column(
          children: [
            Container(
              height: 48,
              width: isWide ? double.infinity : 50,
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: context.colors.text.withValues(alpha: .1),
                ),
              ),
              child: ClipRRect(borderRadius: radius, child: picture),
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    name,
                    maxLines: 1,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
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

class _MotionSwitch extends StatelessWidget {
  const _MotionSwitch({required this.isOn, required this.onTap});

  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '배경 움직임',
    toggled: isOn,
    // Without it iOS reads a switch that cannot be used.
    enabled: true,
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Text(
              '움직임',
              style: TextStyle(
                color: context.colors.text,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            IgnorePointer(
              child: AppToggleButton(checked: isOn, busy: false, onTap: () {}),
            ),
          ],
        ),
      ),
    ),
  );
}
