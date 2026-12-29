import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/controllers/d_day_photo_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/photo_line.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:duty_it/app/widgets/patient_notice.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The day to count down to, what to call it, and a photo to go with it.
class DDayTray extends StatefulWidget {
  const DDayTray(this.decor, {super.key});

  final DecorController decor;

  @override
  State<DDayTray> createState() => _DDayTrayState();
}

class _DDayTrayState extends State<DDayTray> {
  final _photo = DDayPhotoController.instance;

  DecorController get decor => widget.decor;

  @override
  void dispose() {
    // What came of the last one is not to stand here another time.
    _photo.forget();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final dDay = decor.dDay;
    final picks = decor.picks;
    return TrayPage(
      children: [
        // The one on the page is out of sight, or may be.
        if (dDay != null &&
            (TraySpread.of(context) ||
                decor.isNurse && AdaptiveLayout.isWideWindow(context)))
          Padding(
            padding: const EdgeInsets.fromLTRB(trayMargin, 4, trayMargin, 8),
            child: DDayCard.beside(onDay: decor.choose),
          ),
        if (picks.isEmpty)
          const TrayLine(
            children: [Expanded(child: TrayNote('앞으로 있는 일정이 여기에 나와요'))],
          )
        else
          TrayChoices(
            label: '어느 날까지 셀까요',
            children: [
              for (final day in picks)
                ChoiceTag(
                  key: ValueKey(day),
                  label: [
                    dDay?.date == day ? dDay!.name : decor.nameFor(day),
                    DutyWords.shortDate(day),
                  ].where((part) => part.isNotEmpty).join(' '),
                  isOn: dDay?.date == day,
                  onTap: () => decor.pickDDay(day),
                ),
            ],
          ),
        TrayLine(
          children: dDay == null
              ? const [Expanded(child: TrayNote('달력에서 날을 누르거나 위에서 골라요'))]
              : [
                  Expanded(
                    child: TrayField(
                      key: ValueKey(dDay.date),
                      label: '디데이 이름',
                      hint: '이름',
                      maxLength: DDay.maxName,
                      text: dDay.name,
                      onChanged: decor.nameDDay,
                    ),
                  ),
                  TrayAction(label: '그만 세기', onTap: decor.stopCounting),
                ],
        ),
        if (dDay != null) ...[
          PatientNotice(
            dDay.name,
            onCover: decor.nameDDay,
            margin: trayWarningMargin,
          ),
          PhotoLine(
            photo: _photo,
            hasPhoto: dDay.image != null,
            picture: switch (dDay.picture) {
              final picture? => OwnImage(picture.day, fit: BoxFit.cover),
              null => null,
            },
            invitation: '사진 한 장을 곁들여요',
            note: '카드에 곁들인 사진',
            onPick: _photo.pick,
            onTakeOff: _photo.takeOff,
          ),
        ],
      ],
    );
  });
}

/// The photo beside the day, and the ways to another one.
