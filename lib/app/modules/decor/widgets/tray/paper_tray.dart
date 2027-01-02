import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/paper_ground.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/paper_cell.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/scene_choices.dart';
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
      return TrayPage(
        head: Padding(
          padding: const EdgeInsets.fromLTRB(trayMargin, 2, trayMargin, 8),
          child: AppSegmentedControl(
            isCompact: true,
            segments: const [
              AppSegment(value: true, label: '움직이는 배경'),
              AppSegment(value: false, label: '종이 속지'),
            ],
            selected: shown,
            onSelected: (value) => decor.showsScenes = value,
          ),
        ),
        about: shown,
        children: [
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
    final light = AppSegmentedControl<bool?>(
      isCompact: true,
      segments: const [
        AppSegment(value: null, label: '자동', semanticLabel: '배경의 시간, 자동'),
        AppSegment(value: false, label: '낮', semanticLabel: '배경의 시간, 낮'),
        AppSegment(value: true, label: '밤', semanticLabel: '배경의 시간, 밤'),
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
        SceneChoices(decor, isNight: isNight),
        if (decor.decor.paper is StickerBag) BagGoods(decor),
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
      TrayChoices(
        label: '종이 속지',
        perRow: 3,
        children: [
          NoPaperCell(decor),
          for (final paper in PlainPaper.forCalendar)
            PaperCell(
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
