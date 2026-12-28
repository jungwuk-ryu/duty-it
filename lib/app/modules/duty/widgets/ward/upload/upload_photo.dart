import 'package:duty_it/app/modules/duty/controllers/ward_upload_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_photo.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_reading.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_scene.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// How a photo becomes the ward's roster, before one is asked for.
class UploadPhoto extends StatelessWidget {
  const UploadPhoto({super.key, required this.controller});

  final WardUploadController controller;

  static const _steps = [
    ('표가 다 보이는 사진을 골라요', '이름과 날짜 줄이 모두 나와야 해요'),
    ('이름을 확인해요', '사진 속 이름과 나란히 보여드려요'),
    ('표로 한 번 더 봐요', '모르는 글자와 흐린 칸만 물어봐요'),
  ];

  static const _promise =
      '사진은 이 기기 안에서만 읽고 바로 잊어요. '
      '병동에는 이름과 근무만 올라가요';

  @override
  Widget build(BuildContext context) => Obx(() {
    final problem = controller.problem.value;
    final draft = controller.draft;
    return QuestionPage(
      title: '병동 근무표 올리기',
      question: '근무표를 한 장 찍어요',
      note: '모두의 이름과 근무가 한 번에 들어와요',
      sectionGap: 20,
      sections: [
        if (problem != null)
          ImportProblem(problem, icon: Icons.image_search_rounded),
        if (draft != null)
          ResumeTile(
            title: '읽어 둔 근무표가 있어요',
            note:
                '${draft.month == null ? '' : '${draft.month!.month}월 · '}'
                '${draft.table.rows.length}줄 · 이어서 확인해요',
            onTap: controller.resume,
          ),
        ImportScene(month: controller.visit.month, of: SceneOf.ward),
        const ImportSteps(_steps),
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

/// The photo while it is read.
class UploadReading extends StatelessWidget {
  const UploadReading({super.key, required this.controller});

  final WardUploadController controller;

  @override
  Widget build(BuildContext context) => Obx(
    () => ReadingPage(
      title: '근무표 읽는 중',
      message: switch (controller.found.value) {
        null => '이름과 날짜 칸을 맞추고 있어요',
        final table => '${table.rows.length}줄 · ${table.shown}일을 읽고 있어요',
      },
      picture: PictureInReading(
        image: controller.photo.value,
        // As photos mostly are.
        usualRatio: 4 / 3,
      ),
      promise: '이 기기 안에서 읽어요. 사진은 어디에도 보내지 않아요',
      onBack: controller.back,
    ),
  );
}
