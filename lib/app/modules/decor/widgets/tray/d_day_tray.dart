import 'package:duty_it/app/modules/decor/controllers/d_day_photo_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/d_day_choices.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/patient_notice.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The day to count down to, what to call it, and what stands beside it.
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
    final tags = dDayTags(decor);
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
        if (tags.isEmpty)
          const TrayLine(children: [Expanded(child: TrayNote('앞으로 있는 일정 없음'))])
        else
          TrayChoices(label: '셀 날', children: tags),
        TrayLine(
          children: dDay == null
              ? const [Expanded(child: TrayNote('달력에서 누르거나 위에서 고르기'))]
              : [
                  Expanded(child: DDayNameField(decor, dDay)),
                  TrayAction(label: '그만 세기', onTap: decor.stopCounting),
                ],
        ),
        if (dDay != null) ...[
          PatientNotice(
            dDay.name,
            onCover: decor.nameDDay,
            margin: trayWarningMargin,
          ),
          DDayPictureLine(decor, dDay),
          DDayItems(decor, dDay),
        ],
      ],
    );
  });
}
