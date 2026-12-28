import 'package:duty_it/app/core/decor/decor_ideas.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The items to stand on the day: those that go with it, or a whole pack.
class ItemTray extends StatelessWidget {
  const ItemTray(this.decor, {super.key});

  final DecorController decor;

  String _reasonOf(DecorItem item, List<DecorIdea> ideas) {
    for (final idea in ideas) {
      if (idea.item == item) return idea.reason;
    }
    if (item case PackItem(isLiving: false)) return item.pack.label;
    return decor.isNurse ? '근무가 바뀌면 모습도 바뀌어요' : '일정에 따라 모습이 바뀌어요';
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final day = decor.day;
    final pack = decor.pack.value;
    final chosen = decor.item;
    final pose = decor.poseOn(day);
    final ideas = decor.ideas.on(day);
    final items = pack == null ? DecorIdeas.offered(ideas) : DecorItem.of(pack);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrayRow(
          label: '소품 묶음',
          children: [
            for (final each in [null, ...DecorPack.values])
              TrayChip(
                label: each?.shortLabel ?? '추천',
                isOn: each == pack,
                onTap: () => decor.pack.value = each,
              ),
          ],
        ),
        TrayRow(
          key: ValueKey(pack),
          label: pack?.label ?? '추천 소품',
          children: [
            for (final item in items)
              ItemCell(
                item,
                pose: pose,
                isOn: item == chosen,
                onTap: () => decor.putItem(item),
              ),
          ],
        ),
        if (chosen != null)
          TrayLine(
            children: [
              Expanded(child: TrayNote(_reasonOf(chosen, ideas))),
              StepButton(
                icon: Icons.chevron_left_rounded,
                label: '앞날로 옮기기',
                onTap: decor.canMoveItem(-1) ? () => decor.shiftItem(-1) : null,
              ),
              StepButton(
                icon: Icons.chevron_right_rounded,
                label: '뒷날로 옮기기',
                onTap: decor.canMoveItem(1) ? () => decor.shiftItem(1) : null,
              ),
              TrayAction(label: '치우기', onTap: () => decor.putItem(chosen)),
            ],
          )
        else if (pack == null)
          TrayLine(
            children: [
              Expanded(
                child: TrayNote(DecorIdeas.reasonsOf(ideas) ?? '자주 쓰는 소품'),
              ),
              TrayAction(label: '이달 추천 한 번에', onTap: decor.putIdeas),
            ],
          ),
      ],
    );
  });
}

/// An item to choose, standing in its cell as it would on the day.
class ItemCell extends StatelessWidget {
  const ItemCell(
    this.item, {
    super.key,
    required this.pose,
    required this.isOn,
    required this.onTap,
  });

  final DecorItem item;
  final ItemPose pose;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TrayCell(
    label: item.name,
    isOn: isOn,
    onTap: onTap,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ItemPicture(
          item,
          pose: pose,
          unit: ItemPicture.unitFor(
            item.shape(pose),
            width: 46,
            height: 43,
            most: 23,
          ),
        ),
      ),
    ),
  );
}
