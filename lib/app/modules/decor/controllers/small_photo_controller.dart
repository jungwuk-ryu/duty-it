import 'dart:async';

import 'package:duty_it/app/core/pictures/square_photo.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/duty/controllers/picture_asking.dart';
import 'package:duty_it/app/services/duty/picture_picker.dart';
import 'package:duty_it/app/services/pictures/item_workshop.dart';
import 'package:duty_it/app/services/pictures/thing_finder.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Gets a photo to go with something. Only a small square of it is kept, and
/// none of a screen or of papers, which a patient's details may be on.
abstract class SmallPhotoController extends GetxController with PictureAsking {
  SmallPhotoController({
    this.picker = const PicturePicker(),
    this._finder = const ThingFinder(),
    this._workshop = const ItemWorkshop(),
  });

  @override
  final PicturePicker picker;
  final ThingFinder _finder;
  final ItemWorkshop _workshop;

  /// Whether one that was picked is still being looked at.
  final isAdding = false.obs;

  /// The one that is, once it came from the phone's photos.
  final picked = Rxn<Uint8List>();

  /// Whether the last one was left out because it shows a screen or papers.
  final isRefused = false.obs;

  /// Whether the phone could not tell that of the last one.
  final isUnsure = false.obs;

  /// Whether there is still something for it to go with.
  bool get isWanted => true;

  /// How many pixels the small square may have across, the best first.
  List<int> get sides => SquarePhoto.forCard;

  /// Puts the small square there. Throws where the phone has no room for it.
  Future<void> keep(Uint8List file);

  /// Leaves what came of the last one behind.
  void forget() {
    problem.value = null;
    isRefused.value = false;
    isUnsure.value = false;
  }

  Future<void> pick() async {
    if (isAdding.value) return;
    final pictures = await askForPictures(most: 1);
    if (pictures.isEmpty) return;
    forget();
    isAdding.value = true;
    try {
      await _add(picked.value = await pictures.first());
    } catch (error, stack) {
      // One that cannot be opened is no picture, or of a kind the phone does
      // not know.
      unawaited(reportError('Photo left out (${error.runtimeType})', stack));
      problem.value = '사진을 열지 못했어요. JPG나 PNG 사진으로 골라주세요';
    } finally {
      isAdding.value = false;
      picked.value = null;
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
    final file = await _workshop.square(pixels, sides: sides);
    // It may have been given up meanwhile.
    if (!isWanted) return;
    try {
      await keep(file);
    } catch (error, stack) {
      unawaited(reportError('Photo not kept (${error.runtimeType})', stack));
      problem.value = '기기에 저장하지 못했어요. 저장 공간을 확인해주세요';
      return;
    }
    isUnsure.value = isPaper == null;
    HapticFeedback.selectionClick();
  }
}
