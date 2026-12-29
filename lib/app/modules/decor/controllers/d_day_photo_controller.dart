import 'dart:async';

import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/picture_asking.dart';
import 'package:duty_it/app/services/duty/picture_picker.dart';
import 'package:duty_it/app/services/pictures/item_workshop.dart';
import 'package:duty_it/app/services/pictures/thing_finder.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Gets a photo to go beside the day that is counted down to. Only a small
/// square of it is kept.
class DDayPhotoController extends GetxController with PictureAsking {
  DDayPhotoController({
    this.picker = const PicturePicker(),
    this._finder = const ThingFinder(),
    this._workshop = const ItemWorkshop(),
  });

  static DDayPhotoController get instance =>
      Get.isRegistered<DDayPhotoController>()
      ? Get.find<DDayPhotoController>()
      : Get.put(DDayPhotoController());

  @override
  final PicturePicker picker;
  final ThingFinder _finder;
  final ItemWorkshop _workshop;

  final DecorController _decor = Get.find<DecorController>();

  /// Whether one that was picked is still being looked at.
  final isAdding = false.obs;

  /// Whether the last one was left out because it shows a screen or papers.
  final isRefused = false.obs;

  /// Whether the phone could not tell that of the last one.
  final isUnsure = false.obs;

  /// Leaves what came of the last one behind.
  void forget() {
    problem.value = null;
    isRefused.value = false;
    isUnsure.value = false;
  }

  Future<void> pick() async {
    if (isAdding.value) return;
    final picked = await askForPictures(most: 1);
    if (picked.isEmpty) return;
    forget();
    isAdding.value = true;
    try {
      await _add(await picked.first());
    } catch (error, stack) {
      // One that cannot be opened is no picture, or of a kind the phone does
      // not know.
      unawaited(reportError('Photo left out (${error.runtimeType})', stack));
      problem.value = '사진을 열지 못했어요. JPG나 PNG 사진으로 골라주세요';
    } finally {
      isAdding.value = false;
      forgetPictures();
    }
  }

  Future<void> _add(Uint8List? encoded) async {
    if (encoded == null) {
      problem.value = '사진을 가져오지 못했어요. 다른 사진을 골라주세요';
      return;
    }
    final (:pixels, :image) = await _workshop.open(encoded);
    image.dispose();
    final isPaper = await _finder.isPaper(pixels);
    if (isPaper ?? false) {
      isRefused.value = true;
      return;
    }
    final file = await _workshop.square(pixels);
    // It may have been given up meanwhile.
    if (_decor.dDay == null) return;
    try {
      await _decor.book.setDDayPicture(file);
    } catch (error, stack) {
      unawaited(reportError('Photo not kept (${error.runtimeType})', stack));
      problem.value = '기기에 저장하지 못했어요. 저장 공간을 확인해주세요';
      return;
    }
    isUnsure.value = isPaper == null;
    HapticFeedback.selectionClick();
  }

  void takeOff() {
    forget();
    _decor.dropDDayPicture();
  }
}
