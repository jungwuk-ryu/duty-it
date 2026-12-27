import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_scene.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What moving in takes, before anything is asked for.
class ImportStart extends StatelessWidget {
  const ImportStart({super.key, required this.controller});

  final DutyImportController controller;

  static const _steps = [
    ('한 달이 다 보이게 캡처해요', '‘이미지로 공유’가 있는 앱이면 그 그림이 제일 잘 읽혀요'),
    ('캡처를 골라요', '여러 달을 한꺼번에 골라도 돼요'),
    ('모르는 표시만 알려줘요', '채우기 전에 달력으로 먼저 보여드려요'),
  ];

  static const _promise =
      '근무만 옮겨 와요. 메모와 스티커는 쓰던 앱에 그대로 남아요. '
      '캡처는 이 기기 안에서만 읽고 바로 잊어요';

  @override
  Widget build(BuildContext context) => Obx(() {
    final problem = controller.problem.value;
    final months = controller.import?.months;
    return QuestionPage(
      title: '쓰던 달력에서 옮겨오기',
      question: '쓰던 달력에서 옮겨오기',
      note: '캡처 몇 장이면 지난달까지 한 번에 채워요',
      sectionGap: 20,
      sections: [
        if (problem != null) _Problem(problem),
        if (months != null)
          SettingsCard(
            child: SettingsTile(
              icon: Icons.event_available_rounded,
              title: '읽어 둔 달력이 있어요',
              subtitle:
                  '${_span([for (final month in months) month.month])}'
                  ' · 이어서 확인해요',
              trailing: const SettingsChevron(),
              onTap: controller.resume,
            ),
          ),
        ImportScene(month: controller.currentMonth),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            for (final (index, (title, note)) in _steps.indexed)
              _Step(index + 1, title, note),
          ],
        ),
        Text(
          AppUtils.keepWords(_promise),
          semanticsLabel: _promise,
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 13,
            height: 1.55,
          ),
        ),
      ],
      button: AppNormalButton(text: '캡처 고르기', onTap: controller.pick),
      onBack: AppUtils.back,
    );
  });

  static String _span(List<DateTime> months) {
    final names = [for (final month in months) '${month.month}월'];
    return names.length == 1 ? names.single : '${names.first}–${names.last}';
  }
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.title, this.note);

  final int number;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 13,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.mutedSurface,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: colors.text,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 1,
              children: [
                Text(
                  AppUtils.keepWords(title),
                  semanticsLabel: title,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.45,
                  ),
                ),
                Text(
                  AppUtils.keepWords(note),
                  semanticsLabel: note,
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 13, 16, 13),
        decoration: BoxDecoration(
          color: duty.warnSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Icon(
              Icons.image_search_rounded,
              size: 20,
              color: duty.warnSurfaceInk,
            ),
            Expanded(
              child: Text(
                AppUtils.keepWords(text),
                semanticsLabel: text,
                style: TextStyle(
                  color: duty.warnSurfaceInk,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
