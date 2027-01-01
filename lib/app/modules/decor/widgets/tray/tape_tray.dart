import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/pick_up.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/patient_notice.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The tapes to run across some days, with the length and the words of the one
/// over the day.
class TapeTray extends StatelessWidget {
  const TapeTray(this.decor, {super.key});

  final DecorController decor;

  @override
  Widget build(BuildContext context) => Obx(() {
    final at = decor.tape;
    final day = decor.day;
    final patterns = TrayChoices(
      label: '테이프 무늬',
      perRow: 4,
      children: [
        for (final pattern in TapePattern.values)
          PickUp.tape(
            pattern,
            child: TapeCell(
              pattern,
              isOn: at?.tape.pattern == pattern,
              onTap: () => decor.putTape(pattern),
            ),
          ),
      ],
    );
    if (at == null) {
      return TrayPage(
        spacing: 6,
        children: [
          patterns,
          TrayLine(
            children: [
              Expanded(
                child: TrayNote(
                  '무늬를 누르면 ${DutyWords.date(day)}부터 붙여요. '
                  '${AdaptiveLayout.isWideWindow(context) ? '날짜로 끌어다 놓아도 돼요. ' : ''}'
                  '${decor.isNurse ? '같은 근무가 이어지면' : '며칠짜리 일정이면'} 그만큼 길게요.',
                ),
              ),
            ],
          ),
        ],
      );
    }
    final tape = at.tape;
    final length = Semantics(
      container: true,
      explicitChildNodes: true,
      label: '테이프 길이',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StepButton(
            icon: Icons.remove_rounded,
            label: '하루 줄이기',
            onTap: decor.canStretchTape(-1)
                ? () => decor.stretchTape(-1)
                : null,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 26),
            child: Text(
              '${tape.days}일',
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
            icon: Icons.add_rounded,
            label: '하루 늘리기',
            onTap: decor.canStretchTape(1) ? () => decor.stretchTape(1) : null,
          ),
        ],
      ),
    );
    final field = Expanded(
      child: TrayField(
        key: ValueKey(at.start),
        label: '테이프 글씨',
        hint: '테이프에 적기',
        maxLength: DecorTape.maxText,
        text: tape.text,
        onChanged: decor.writeOnDay,
      ),
    );
    final off = TrayAction(label: '떼기', onTap: decor.takeTapeOff);
    return TrayPage(
      spacing: 6,
      children: [
        patterns,
        if (stacksForText(context)) ...[
          TrayLine(children: [length, const Spacer(), off]),
          TrayLine(children: [field]),
        ] else
          TrayLine(children: [length, field, off]),
        PatientNotice(
          tape.text,
          onCover: decor.writeOnDay,
          margin: trayWarningMargin,
        ),
      ],
    );
  });
}

/// A tape to choose, with its name on it.
class TapeCell extends StatelessWidget {
  const TapeCell(
    this.pattern, {
    super.key,
    required this.isOn,
    required this.onTap,
  });

  final TapePattern pattern;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TrayCell(
    label: pattern.label,
    isOn: isOn,
    onTap: onTap,
    width: 84,
    child: Center(
      child: SizedBox(
        width: 68,
        child: TapeStrip(pattern: pattern, text: pattern.label, height: 24),
      ),
    ),
  );
}
