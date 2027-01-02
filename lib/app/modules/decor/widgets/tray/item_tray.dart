import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_ideas.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_item_cell.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_own_item.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_items_grid.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_landing.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/pick_up.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_box.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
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
    return switch (item) {
      OwnItem() => '내가 만든 스티커',
      PackItem(isLiving: false) => item.pack.label,
      PackItem() => decor.isNurse ? '근무에 따라 바뀌는 모습' : '일정에 따라 바뀌는 모습',
    };
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    if (decor.isSorting) {
      return TrayPage(
        about: DecorTool.item,
        children: [
          OwnItemsGrid(decor),
          const PlusBox(
            margin: EdgeInsets.fromLTRB(trayMargin, 10, trayMargin, 0),
          ),
          const SizedBox(height: 4),
        ],
      );
    }
    final day = decor.day;
    final offersOwn = decor.offersOwnItems;
    final pack = switch (decor.pack.value) {
      DecorPack.own when !offersOwn => null,
      final pack => pack,
    };
    // What is on the day has to wait for the one that is to get its own.
    final chosen = decor.waiting == null ? decor.item : null;
    final ideas = decor.ideas.on(day);
    final items = pack == null
        ? const <DecorItem>[]
        : decor.decor.itemsIn(pack);
    final packs = [
      for (final pack in DecorPack.on(day))
        if (pack != DecorPack.own || offersOwn) pack,
    ];
    Widget cells(DecorPack pack, List<DecorItem> items) {
      // Beside the calendar it is in sight already.
      final leadsOn =
          pack == DecorPack.own || offersOwn && !TraySpread.of(context);
      final at = items.indexWhere(decor.isPicked);
      return TrayChoices(
        key: ValueKey(pack),
        label: pack.label,
        perRow: 6,
        // There may be a great many of one's own.
        cell: pack == DecorPack.own ? TrayCell.usual : null,
        chosen: at < 0 ? null : at + (leadsOn ? 1 : 0),
        children: [
          if (leadsOn)
            MakeItemCell(
              counts: pack == DecorPack.own,
              onTap: () => unawaited(makeItemForCalendar()),
            ),
          for (final item in items) _pick(decor, item),
          if (pack == DecorPack.own)
            for (var i = 0; i < FreePlace.countBeside(items.length); i++)
              const FreePlace(),
        ],
      );
    }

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
        if (pack == null)
          OfferedItems(decor, leadsOn: offersOwn)
        else
          cells(pack, items),
        _DayLine(
          decor,
          note: pack == DecorPack.own
              ? items.isEmpty
                    ? '사진 속 물건으로 만들기'
                    : null
              : chosen != null
              ? _reasonOf(chosen, ideas)
              : pack == null
              ? DecorIdeas.reasonsOf(ideas) ?? '자주 쓰는 스티커'
              : null,
          roomForNote: pack == null && chosen == null ? 350 : 290,
          actions: [
            if (chosen != null)
              TrayAction(label: '떼기', onTap: () => decor.putItem(chosen))
            else if (pack == null)
              TrayAction(label: '이달 추천 한 번에', onTap: decor.putIdeas),
            // Whatever is on the day: it is about all of them.
            if (pack == DecorPack.own && items.isNotEmpty)
              TrayAction(
                label: '관리',
                spoken: '내 스티커 관리',
                onTap: decor.startSorting,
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

/// Which day it is about, with arrows to the ones beside it, and what can be
/// done there. The arrows stay where they are from day to day.
class _DayLine extends StatelessWidget {
  const _DayLine(
    this.decor, {
    required this.note,
    required this.roomForNote,
    required this.actions,
  });

  final DecorController decor;
  final String? note;

  /// How wide the line has to be for the [note] to say anything beside the
  /// [actions], where text has its usual size.
  final double roomForNote;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final steps = Semantics(
      container: true,
      explicitChildNodes: true,
      label: '꾸밀 날',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StepButton(
            icon: Icons.chevron_left_rounded,
            label: '전날',
            onTap: () => decor.step(-1),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 34),
            child: Text(
              '${decor.day.day}일',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.text,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          StepButton(
            icon: Icons.chevron_right_rounded,
            label: '다음 날',
            onTap: () => decor.step(1),
          ),
        ],
      ),
    );
    final note = switch (this.note) {
      final note? => Expanded(child: TrayNote(note, maxLines: 2)),
      null => const Spacer(),
    };
    // Smaller rather than out of the line.
    final shrunk = Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Row(spacing: 6, children: actions),
      ),
    );
    if (stacksForText(context)) {
      return Column(
        children: [
          TrayLine(children: [steps, note]),
          if (actions.isNotEmpty) TrayLine(children: [shrunk]),
        ],
      );
    }
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, room) => TrayLine(
        children: room.maxWidth >= roomForNote * scale
            ? [steps, note, ...actions]
            : [steps, shrunk],
      ),
    );
  }
}

/// The items that go with the day, and those most use.
class OfferedItems extends StatelessWidget {
  const OfferedItems(this.decor, {super.key, this.leadsOn = false});

  final DecorController decor;

  /// Whether one can be made here as well.
  final bool leadsOn;

  @override
  Widget build(BuildContext context) => Obx(
    () => TrayChoices(
      label: '추천 스티커',
      perRow: 6,
      children: [
        if (leadsOn)
          MakeItemCell(onTap: () => unawaited(makeItemForCalendar())),
        for (final item in DecorIdeas.offered(
          decor.ideas.on(decor.day),
          decor.day,
        ))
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
      isOn: decor.isPicked(item),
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
    child: ItemInCell(
      item,
      pose: pose,
      room: room,
      around: switch (item) {
        OwnItem(:final id) => (picture) => StickerLanding(
          id: id,
          shape: item.shape(pose),
          child: picture,
        ),
        PackItem() => null,
      },
    ),
  );
}
