import 'dart:typed_data';

import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/small_photo_controller.dart';
import 'package:get/get.dart';

/// Gets a photo to go beside the day that is counted down to.
class DDayPhotoController extends SmallPhotoController {
  DDayPhotoController({super.picker, super.finder, super.workshop});

  static DDayPhotoController get instance =>
      Get.isRegistered<DDayPhotoController>()
      ? Get.find<DDayPhotoController>()
      : Get.put(DDayPhotoController());

  final DecorController _decor = Get.find<DecorController>();

  @override
  bool get isWanted => _decor.dDay != null;

  @override
  Future<void> keep(Uint8List file) => _decor.book.setDDayPicture(file);

  void takeOff() {
    forget();
    _decor.dropDDayPicture();
  }
}
