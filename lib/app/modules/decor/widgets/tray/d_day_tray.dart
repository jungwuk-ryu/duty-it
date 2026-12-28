import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The day to count down to, and what to call it.
class DDayTray extends StatelessWidget {
  const DDayTray(this.decor, {super.key});

  final DecorController decor;

  @override
  Widget build(BuildContext context) => Obx(() {
    final dDay = decor.dDay;
    final picks = decor.picks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (picks.isEmpty)
          const TrayLine(
            children: [Expanded(child: TrayNote('앞으로 있는 일정이 여기에 나와요'))],
          )
        else
          TrayRow(
            label: '어느 날까지 셀까요',
            children: [
              for (final day in picks)
                TrayChip(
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
        if (dDay != null) PatientNotice(dDay.name, onCover: decor.nameDDay),
      ],
    );
  });
}
