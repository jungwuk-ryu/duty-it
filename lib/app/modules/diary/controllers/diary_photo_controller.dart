import 'dart:typed_data';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/pictures/square_photo.dart';
import 'package:duty_it/app/modules/decor/controllers/small_photo_controller.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:get/get.dart';

/// Gets a photo to stand on a page of the diary.
class DiaryPhotoController extends SmallPhotoController {
  DiaryPhotoController({super.picker, super.finder, super.workshop});

  static DiaryPhotoController get instance =>
      Get.isRegistered<DiaryPhotoController>()
      ? Get.find<DiaryPhotoController>()
      : Get.put(DiaryPhotoController());

  final DiaryBook _book = Get.find<DiaryBook>();

  /// The page the last one was picked for. Somebody may leaf on while it is
  /// still looked at.
  late DiaryDay _at;

  Future<void> pickFor(DiaryDay at) async {
    if (isAdding.value) return;
    _at = at;
    await pick();
  }

  @override
  List<int> get sides => SquarePhoto.forPage;

  @override
  Future<void> keep(Uint8List file) async {
    final at = _at;
    _book.edit(at, {DiaryPage.photoField: await _book.photos.keep(file)});
  }

  void takeOff(DiaryDay at) {
    forget();
    _book.edit(at, {DiaryPage.photoField: null});
  }
}
