import 'package:duty_it/app/core/friends/ward_draft.dart';
import 'package:duty_it/app/modules/duty/controllers/ward_upload_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_questions.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The signs of the roster only somebody of the ward can explain.
class UploadSigns extends StatelessWidget {
  const UploadSigns({super.key, required this.controller});

  final WardUploadController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final draft = controller.draft!;
    return SignQuestions(
      noun: '표시',
      isFirst: draft.recognized.isEmpty,
      questions: [
        for (final sign in draft.questions)
          SignQuestion(
            key: ObjectKey(sign),
            piece: RosterPiece(controller, cell: sign.sample, height: 46),
            sign: sign,
            where: _placeOf(draft, sign),
            types: controller.roster.usable,
            used: controller.usedTypeIds,
            onAnswer: (answer) => controller.answer(sign, answer),
          ),
      ],
      doneLabel: '표로 확인하기',
      onDone: controller.check,
      onBack: controller.back,
    );
  });

  /// One of the cells to find it in.
  static String _placeOf(WardDraft draft, WardSign sign) {
    final (:row, :day) = sign.sample;
    return '${draft.nameOf(row)}님 $day일${sign.count > 1 ? ' 등' : ''}';
  }
}

/// A cell of the roster as it is on the photo, in its own shape.
class RosterPiece extends StatelessWidget {
  const RosterPiece(
    this.controller, {
    super.key,
    required this.cell,
    this.height = 64,
  });

  final WardUploadController controller;
  final RosterCell cell;
  final double height;

  @override
  Widget build(BuildContext context) {
    final table = controller.draft!.table;
    final box = table.cellOf(table.rows[cell.row], cell.day);
    return SizedBox(
      height: height,
      width: (height * box.width / box.height).clamp(
        height * .56,
        height * 1.44,
      ),
      child: CapturePiece(
        image: controller.picture,
        box: box,
        width: table.picture.width,
        radius: height > 48 ? 10 : 8,
      ),
    );
  }
}
