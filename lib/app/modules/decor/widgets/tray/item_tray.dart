import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_ideas.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_own_item.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_items_sheet.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/pick_up.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The items to stand on the day: those that go with it, or a whole pack.
class ItemTray extends StatelessWidget {
  const ItemTray(this.decor, {super.key});

  final DecorController decor;

  /// So many are shown one by one.
  static const _fewSlots = 5;

  String _reasonOf(DecorItem item, List<DecorIdea> ideas) {
    for (final idea in ideas) {
      if (idea.item == item) return idea.reason;
    }
    return switch (item) {
      OwnItem() => '내가 만든 스티커',
      PackItem(isLiving: false) => item.pack.label,
      PackItem() => decor.isNurse ? '근무가 바뀌면 모습도 바뀌어요' : '일정에 따라 모습이 바뀌어요',
    };
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final day = decor.day;
    final offersOwn = decor.offersOwnItems;
    final pack = switch (decor.pack.value) {
      DecorPack.own when !offersOwn => null,
      final pack => pack,
    };
    final chosen = decor.item;
    final ideas = decor.ideas.on(day);
    final items = pack == null
        ? const <DecorItem>[]
        : decor.decor.itemsIn(pack);
    final slots = PlusService.current?.itemSlots;
    final packs = [
      for (final pack in DecorPack.values)
        if (pack != DecorPack.own || offersOwn) pack,
    ];
    Widget cells(DecorPack pack, List<DecorItem> items) => TrayChoices(
      key: ValueKey(pack),
      label: pack.label,
      perRow: 6,
      children: [
        if (pack == DecorPack.own) _MakeCell(count: items.length, slots: slots),
        for (final item in items) _pick(decor, item),
        if (pack == DecorPack.own && slots != null && slots <= _fewSlots)
          for (var i = items.length; i < slots; i++) const _FreePlace(),
      ],
    );
    return TrayPage(
      head: ChoiceRow(
        margin: trayMargin,
        label: '스티커 묶음',
        children: [
          for (final each in [null, ...packs])
            ChoiceTag(
              label: each?.shortLabel ?? '추천',
              isOn: each == pack,
              onTap: () => decor.pack.value = each,
            ),
        ],
      ),
      about: pack,
      children: [
        if (pack == null) OfferedItems(decor) else cells(pack, items),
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
              TrayAction(label: '떼기', onTap: () => decor.putItem(chosen)),
            ],
          )
        else if (pack == null)
          TrayLine(
            children: [
              Expanded(
                child: TrayNote(DecorIdeas.reasonsOf(ideas) ?? '자주 쓰는 스티커'),
              ),
              TrayAction(label: '이달 추천 한 번에', onTap: decor.putIdeas),
            ],
          )
        else if (pack == DecorPack.own)
          TrayLine(
            children: [
              Expanded(
                child: TrayNote(items.isEmpty ? '사진 속 물건으로 만들어요' : '계정에 보관해요'),
              ),
              if (items.isNotEmpty)
                TrayAction(
                  label: '관리',
                  onTap: () => unawaited(
                    OwnItemsSheet.show(Navigator.of(context).context),
                  ),
                ),
            ],
          ),
        // Beside the calendar there is room for all of them.
        if (pack == null && TraySpread.of(context))
          for (final each in packs) ...[
            _Heading(each.label),
            cells(each, decor.decor.itemsIn(each)),
          ],
      ],
    );
  });
}

/// The items that go with the day, and those most use.
class OfferedItems extends StatelessWidget {
  const OfferedItems(this.decor, {super.key});

  final DecorController decor;

  @override
  Widget build(BuildContext context) => Obx(
    () => TrayChoices(
      label: '추천 스티커',
      perRow: 6,
      children: [
        for (final item in DecorIdeas.offered(decor.ideas.on(decor.day)))
          _pick(decor, item),
      ],
    ),
  );
}

/// An item to put on the day with a tap, or to carry to another.
Widget _pick(DecorController decor, DecorItem item) {
  final pose = decor.poseOn(decor.day);
  return PickUp.item(
    item,
    pose: pose,
    room: ItemCell.room,
    child: ItemCell(
      item,
      pose: pose,
      isOn: item == decor.item,
      onTap: () => decor.putItem(item),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(trayMargin + 2, 16, trayMargin, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(
          color: context.colors.text,
          fontSize: 14,
          fontWeight: FontWeight.w800,
          height: 1.4,
        ),
      ),
    ),
  );
}

/// Leads to a new item out of a photo.
class _MakeCell extends StatelessWidget {
  const _MakeCell({required this.count, required this.slots});

  final int count;

  /// How many there is room for; null while nobody knows.
  final int? slots;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final slots = this.slots;
    return TrayCell(
      label:
          '사진으로 내 스티커 만들기'
          '${slots == null ? '' : ', $slots칸 중 $count칸 씀'}',
      isOn: false,
      onTap: () => unawaited(makeOwnItem()),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_rounded, size: 24, color: colors.text),
          if (slots != null)
            Text(
              '$count/$slots',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
        ],
      ),
    );
  }
}

/// Where another item of one's own may stand.
class _FreePlace extends StatelessWidget {
  const _FreePlace();

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 58,
    child: CustomPaint(
      painter: DashedOutlinePainter(color: context.colors.border, radius: 18),
    ),
  );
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

  /// What an item takes of its cell at most.
  static const room = Size(46, 43);

  final DecorItem item;
  final ItemPose pose;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TrayCell(
    label: item.name,
    isOn: isOn,
    onTap: onTap,
    child: ItemInCell(item, pose: pose, room: room),
  );
}
