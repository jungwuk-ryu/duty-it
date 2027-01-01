import 'package:duty_it/app/modules/duty/controllers/ward_upload_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/stepped_page.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/upload/upload_check.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/upload/upload_names.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/upload/upload_photo.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/upload/upload_signs.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Puts a roster in for the whole ward, from one photo of it.
class WardUploadView extends GetView<WardUploadController> {
  const WardUploadView({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final step = controller.step.value;
    return SteppedPage(
      step: step,
      isFirst: controller.isFirstStep,
      onBack: controller.back,
      child: switch (step) {
        UploadStep.photo => UploadPhoto(controller: controller),
        UploadStep.reading => UploadReading(controller: controller),
        UploadStep.names => UploadNames(controller: controller),
        UploadStep.signs => UploadSigns(controller: controller),
        UploadStep.check => UploadCheck(controller: controller),
      },
    );
  });
}
