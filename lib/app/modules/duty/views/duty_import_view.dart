import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_check.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_person.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_phone.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_photo.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_questions.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_reading.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_row.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_start.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Brings in duties from wherever somebody has them now.
class DutyImportView extends GetView<DutyImportController> {
  const DutyImportView({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final step = controller.step.value;
    return PopScope(
      canPop: controller.isFirstStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.back();
      },
      child: ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: AnimatedSwitcher(
          duration: DuoMotion.durationOf(context),
          child: KeyedSubtree(
            key: ValueKey(step),
            child: switch (step) {
              ImportStep.start => ImportStart(controller: controller),
              ImportStep.photo => ImportPhoto(controller: controller),
              ImportStep.reading => ImportReading(controller: controller),
              ImportStep.row => ImportRow(controller: controller),
              ImportStep.phone => ImportPhone(controller: controller),
              ImportStep.person => ImportPerson(controller: controller),
              ImportStep.questions => ImportQuestions(controller: controller),
              ImportStep.check => ImportCheck(controller: controller),
            },
          ),
        ),
      ),
    );
  });
}
