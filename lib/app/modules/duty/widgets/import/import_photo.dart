import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_scene.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// How the ward's roster gets into the calendar, before a photo is asked for.
class ImportPhoto extends StatelessWidget {
  const ImportPhoto({super.key, required this.controller});

  final DutyImportController controller;

  static const _steps = [
    ('표가 다 보이는 사진을 골라요', '날짜 줄과 내 이름 줄이 같이 나와야 해요'),
    ('내 줄을 눌러요', '이름은 읽지 않아요. 직접 눌러 알려주세요'),
    ('모르는 글자만 알려줘요', '채우기 전에 달력으로 먼저 보여드려요'),
  ];

  static const _promise =
      '사진은 이 기기 안에서만 읽고 바로 잊어요. '
      '다른 사람의 근무는 저장하지 않아요';

  @override
  Widget build(BuildContext context) => Obx(() {
    final problem = controller.problem.value;
    final import = controller.import;
    return QuestionPage(
      title: '근무표 사진으로 넣기',
      question: '근무표 사진으로 넣기',
      note: '내 줄만 누르면 한 달이 채워져요',
      sectionGap: 20,
      sections: [
        if (problem != null)
          ImportProblem(problem, icon: Icons.image_search_rounded),
        if (import != null)
          ImportResume(import: import, onTap: controller.resume),
        ImportScene(month: controller.currentMonth, of: SceneOf.row),
        const ImportSteps(_steps),
        ImportOtherWays(controller: controller, than: ImportSource.photo),
        const RecordNote(_promise, top: 0),
      ],
      button: PhotoButtons(
        onPick: controller.pick,
        onTake: controller.canTake.value ? controller.take : null,
      ),
      onBack: controller.leaveStep,
    );
  });
}

/// A photo out of the library, or one taken now where the phone can.
class PhotoButtons extends StatelessWidget {
  const PhotoButtons({super.key, required this.onPick, required this.onTake});

  final Future<void> Function() onPick;
  final Future<void> Function()? onTake;

  @override
  Widget build(BuildContext context) {
    final onTake = this.onTake;
    final pick = AppNormalButton(text: '사진 고르기', onTap: onPick);
    if (onTake == null) return pick;
    final take = OutlinedButton(
      onPressed: onTake,
      style: OutlinedButton.styleFrom(
        foregroundColor: context.colors.text,
        side: BorderSide(color: context.colors.border),
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: const Text('사진 찍기'),
    );
    if (stacksForText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [take, pick],
      );
    }
    return Row(
      spacing: 8,
      children: [
        Expanded(child: take),
        Expanded(child: pick),
      ],
    );
  }
}
