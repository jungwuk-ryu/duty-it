import 'package:duty_it/app/core/decor/sticker_finish.dart';
import 'package:duty_it/app/modules/decor/controllers/own_item_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_cut.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_looks.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_photo.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_reveal.dart';
import 'package:duty_it/app/modules/duty/widgets/stepped_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Makes an item for the calendar of something on a photo.
class OwnItemView extends GetView<OwnItemController> {
  const OwnItemView({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final step = controller.step.value;
    return SteppedPage(
      step: step,
      isFirst: controller.isFirstStep,
      onBack: controller.back,
      child: switch (step) {
        MakeStep.photo => OwnPhoto(controller: controller),
        MakeStep.cut => OwnCut(controller: controller),
        MakeStep.look => OwnLooks(controller: controller),
        MakeStep.made => StickerReveal(
          id: controller.visit.made,
          picture: controller.shownLarge,
          name: controller.nameToSave,
          isHologram: controller.finish.value.shine == StickerShine.hologram,
          onDone: controller.leaveStep,
        ),
      },
    );
  });
}
