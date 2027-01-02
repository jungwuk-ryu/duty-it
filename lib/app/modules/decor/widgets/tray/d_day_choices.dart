import 'dart:async';

import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/controllers/d_day_photo_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/months_in_use.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_item_cell.dart';
import 'package:duty_it/app/modules/decor/widgets/own/make_own_item.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/photo_line.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The days that could be counted down to, each with what there is on it. They
/// are read inside an [Obx].
List<Widget> dDayTags(DecorController decor, {MonthsInUse? months}) {
  final dDay = decor.dDay;
  return [
    for (final day in decor.picksFrom(months))
      ChoiceTag(
        key: ValueKey(day),
        label: [
          dDay?.date == day ? dDay!.name : decor.nameFor(day, months: months),
          DutyWords.shortDate(day),
        ].where((part) => part.isNotEmpty).join(' '),
        isOn: dDay?.date == day,
        onTap: () => decor.pickDDay(day, months: months),
      ),
  ];
}

/// What it is called. Another day has a field of its own.
class DDayNameField extends StatelessWidget {
  const DDayNameField(this.decor, this.dDay, {super.key});

  final DecorController decor;
  final DDay dDay;

  @override
  Widget build(BuildContext context) => TrayField(
    key: ValueKey(dDay.date),
    label: '디데이 이름',
    hint: '이름',
    maxLength: DDay.maxName,
    text: dDay.name,
    onChanged: decor.nameDDay,
  );
}

/// What stands beside it: a photo, or the item that was put there.
class DDayPictureLine extends StatelessWidget {
  const DDayPictureLine(
    this.decor,
    this.dDay, {
    super.key,
    this.margin = trayMargin,
  });

  final DecorController decor;
  final DDay dDay;
  final double margin;

  @override
  Widget build(BuildContext context) {
    final photo = DDayPhotoController.instance;
    return Obx(() {
      final item = decor.dDayItem;
      final hasPhoto = dDay.image != null;
      return PhotoLine(
        photo: photo,
        hasPhoto: hasPhoto,
        picture: switch ((dDay.picture, item)) {
          (final picture?, _) => OwnImage(picture.image, fit: BoxFit.cover),
          (_, final item?) when !hasPhoto => Padding(
            padding: const EdgeInsets.all(4),
            child: FittedBox(
              child: ItemPicture(item, pose: decor.poseOn(dDay.date), unit: 20),
            ),
          ),
          _ => null,
        },
        invitation: '사진이나 스티커',
        note: hasPhoto
            ? '카드에 넣은 사진'
            : item != null
            ? '카드에 붙인 스티커'
            : null,
        margin: margin,
        onPick: photo.pick,
        onTakeOff: photo.takeOff,
      );
    });
  }
}

/// The items that could stand beside it: one's own, and all that come with the
/// app.
class DDayItems extends StatelessWidget {
  const DDayItems(this.decor, this.dDay, {super.key, this.margin = trayMargin});

  final DecorController decor;
  final DDay dDay;
  final double margin;

  /// What is made from here is made to stand here.
  Future<void> _make() async {
    final id = await makeOwnItem();
    final item = decor.decor.own[id];
    if (item != null && decor.dDayItem != item) decor.putBesideDDay(item);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final chosen = decor.dDayItem;
    final pose = decor.poseOn(dDay.date);
    final leadsOn = decor.offersOwnItems;
    final items = [
      for (final pack in DecorPack.on(dDay.date))
        if (pack != DecorPack.own || leadsOn) ...decor.decor.itemsIn(pack),
    ];
    final at = chosen == null ? -1 : items.indexOf(chosen);
    return TrayChoices(
      label: '디데이 스티커',
      margin: margin,
      perRow: 6,
      cell: TrayCell.usual,
      chosen: at < 0 ? null : at + (leadsOn ? 1 : 0),
      children: [
        if (leadsOn) MakeItemCell(onTap: () => unawaited(_make())),
        for (final item in items)
          ItemCell(
            item,
            pose: pose,
            isOn: item == chosen,
            onTap: () => decor.putBesideDDay(item),
          ),
      ],
    );
  });
}
