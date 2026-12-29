import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tape_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:duty_it/app/widgets/patient_notice.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Words for the day, or a title for the month.
class TextTray extends StatelessWidget {
  const TextTray(this.decor, {super.key});

  final DecorController decor;

  @override
  Widget build(BuildContext context) => Obx(() {
    final writesTitle = decor.writesTitle.value;
    final day = decor.day;
    final title = decor.decor.titleOf(decor.month);
    final at = decor.tape;
    final text = writesTitle ? title?.text ?? '' : at?.tape.text ?? '';
    final write = writesTitle ? decor.writeTitle : decor.writeOnDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(trayMargin, 2, trayMargin, 6),
          child: AppSegmentedControl(
            isCompact: true,
            segments: const [
              AppSegment(value: false, label: '날짜 메모'),
              AppSegment(value: true, label: '이달 제목'),
            ],
            selected: writesTitle,
            onSelected: (value) => decor.writesTitle.value = value,
          ),
        ),
        TrayLine(
          children: [
            Expanded(
              child: TrayField(
                key: ValueKey(writesTitle ? decor.month : at?.start ?? day),
                label: writesTitle
                    ? '${decor.month.month}월 제목'
                    : '${DutyWords.date(day)} 메모',
                hint: writesTitle
                    ? '예: ${decor.month.month}월 ${decor.isNurse ? '근무' : '계획'}'
                    : '${DutyWords.date(day)}에 적을 말',
                maxLength: writesTitle ? MonthTitle.maxText : DecorTape.maxText,
                text: text,
                onChanged: write,
              ),
            ),
          ],
        ),
        PatientNotice(text, onCover: write, margin: trayWarningMargin),
        if (writesTitle && title != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: ChoiceRow(
              margin: trayMargin,
              label: '제목 무늬',
              children: [
                for (final pattern in TapePattern.values)
                  TapeCell(
                    pattern,
                    isOn: title.pattern == pattern,
                    onTap: () => decor.putTitlePattern(pattern),
                  ),
              ],
            ),
          ),
      ],
    );
  });
}
