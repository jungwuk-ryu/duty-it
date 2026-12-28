import 'package:flutter/services.dart';

/// Loads one picture, encoded as it was saved. Null when the phone cannot get
/// at it, such as one kept in a cloud while there is no connection.
typedef PictureLoader = Future<Uint8List?> Function();

/// The app may not use the camera, which only the phone's settings undo.
class CameraRefused implements Exception {
  const CameraRefused();
}

/// Lets people pick pictures out of their library, or take one. The phone's own
/// picker and camera do it, so the app never sees more than what comes out of
/// them.
class PicturePicker {
  const PicturePicker();

  static const _channel = MethodChannel('com.dutyit.app/pictures');

  /// More would take the phone long to read, and are a whole year of months.
  static const most = 12;

  /// What was picked, in that order. Empty when the person left the picker.
  Future<List<PictureLoader>> pick({int most = PicturePicker.most}) =>
      _loadersOf('pick', most);

  /// Whether the phone has a camera for [take].
  Future<bool> get canTake async =>
      await _channel.invokeMethod<bool>('canTake') ?? false;

  /// A photo taken now, of a sheet of paper. Empty when the person left the
  /// camera. Throws [CameraRefused] where the app may not use it.
  Future<List<PictureLoader>> take() async {
    try {
      return await _loadersOf('take');
    } on PlatformException catch (error) {
      if (error.code == 'refused') throw const CameraRefused();
      rethrow;
    }
  }

  Future<List<PictureLoader>> _loadersOf(String method, [int? most]) async {
    final count = await _channel.invokeMethod<int>(method, most) ?? 0;
    return [
      for (var index = 0; index < count; index++)
        () => _channel.invokeMethod<Uint8List>('read', index),
    ];
  }

  /// Lets go of what was picked or taken last.
  Future<void> forget() => _channel.invokeMethod<void>('forget');
}
