import 'dart:async';

import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/duty/picture_picker.dart';
import 'package:get/get.dart';

/// Gets pictures from the person for a page that reads them, and says so where
/// none could be had.
mixin PictureAsking on GetxController {
  PicturePicker get picker;

  /// Why the last way led nowhere.
  final problem = RxnString();

  /// Whether the phone can take a photo here and now.
  final canTake = false.obs;

  bool _isAsking = false;

  Future<void> findCamera() async {
    try {
      final canTake = await picker.canTake;
      if (!isClosed) this.canTake.value = canTake;
    } catch (_) {
      // There is still the library to pick from.
    }
  }

  /// What the person picks, none where they left it at that.
  Future<List<PictureLoader>> askForPictures({int most = PicturePicker.most}) =>
      _ask(
        () => picker.pick(most: most),
        otherwise: '사진첩을 열지 못했어요. 잠시 뒤에 다시 해주세요',
      );

  /// A photo they take now.
  Future<List<PictureLoader>> askForPhoto() =>
      _ask(picker.take, otherwise: '카메라를 열지 못했어요. 찍어 둔 사진을 골라주세요');

  Future<List<PictureLoader>> _ask(
    Future<List<PictureLoader>> Function() open, {
    required String otherwise,
  }) async {
    if (_isAsking) return const [];
    _isAsking = true;
    try {
      final picked = await open();
      return isClosed ? const [] : picked;
    } on CameraRefused {
      if (!isClosed) {
        problem.value = '카메라를 쓸 수 없게 되어 있어요. 설정에서 허락하거나 찍어 둔 사진을 골라주세요';
      }
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      if (!isClosed) problem.value = otherwise;
    } finally {
      _isAsking = false;
    }
    return const [];
  }

  /// Lets go of what was picked.
  void forgetPictures() => unawaited(picker.forget().catchError((_) {}));
}
