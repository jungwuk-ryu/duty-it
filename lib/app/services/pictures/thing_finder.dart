import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/thing_choice.dart';
import 'package:duty_it/app/core/pictures/thing_names.dart';
import 'package:flutter/services.dart';

/// Has the phone look at a photo. It does that by itself: the photo is sent
/// nowhere.
class ThingFinder {
  const ThingFinder();

  static const _channel = MethodChannel('com.dutyit.app/pictures');

  /// Whether the phone finds things on photos, before there is one.
  Future<bool> get canFind async {
    try {
      return await _channel.invokeMethod<bool>('canFindThings') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// What stands out on [photo], the largest first. Null where the phone
  /// cannot tell, as Android and older iPhones.
  Future<List<FoundThing>?> find(Pixels photo) async {
    final things = await _ask<List<Object?>>('findThings', photo);
    return things == null
        ? null
        : [
            for (final thing in things.cast<Map<Object?, Object?>>())
              FoundThing(
                CutMask(
                  thing['mask']! as Uint8List,
                  width: photo.width,
                  height: photo.height,
                ),
                name: ThingNames.of((thing['names']! as List).cast<String>()),
              ),
          ];
  }

  /// Whether [photo] shows a screen or a sheet of paper, where a patient could
  /// be read about. Null where the phone cannot tell.
  Future<bool?> isPaper(Pixels photo) => _ask('isPaper', photo);

  Future<T?> _ask<T>(String method, Pixels photo) async {
    try {
      return await _channel.invokeMethod<T>(method, {
        'pixels': photo.bytes,
        'width': photo.width,
        'height': photo.height,
      });
    } on MissingPluginException {
      return null;
    }
  }
}
