import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_scene.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What moving in takes, before anything is asked for.
class ImportStart extends StatelessWidget {
  const ImportStart({super.key, required this.controller});

  final DutyImportController controller;

  static const _steps = [
    ('한 달이 다 보이게 캡처', '‘이미지로 공유’가 있으면 그 그림이 더 정확'),
    ('캡처 고르기', '여러 달 한꺼번에 가능'),
    ('모르는 표시만 알려주기', '채우기 전에 달력으로 미리 보기'),
  ];

  static const _promise = '메모와 스티커는 빼고 근무만. 캡처는 이 기기 안에서만 읽어요';

  @override
  Widget build(BuildContext context) => Obx(() {
    final problem = controller.problem.value;
    final import = controller.import;
    return QuestionPage(
      title: '쓰던 달력에서 옮겨오기',
      question: '쓰던 달력에서 옮겨오기',
      note: '지난달까지 한 번에',
      sectionGap: 20,
      sections: [
        if (problem != null)
          ImportProblem(problem, icon: Icons.image_search_rounded),
        if (import != null)
          ImportResume(import: import, onTap: controller.resume),
        ImportScene(month: controller.currentMonth, of: SceneOf.captures),
        const ImportSteps(_steps),
        ImportOtherWays(controller: controller, than: ImportSource.captures),
        const RecordNote(_promise, top: 0),
      ],
      button: AppNormalButton(text: '캡처 고르기', onTap: controller.pick),
      onBack: controller.leaveStep,
    );
  });
}
