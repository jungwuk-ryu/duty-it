import 'package:flutter/services.dart';

/// Loads one picture, encoded as it was saved. Null when the phone cannot get
/// at it, such as one kept in a cloud while there is no connection.
typedef PictureLoader = Future<Uint8List?> Function();

/// Lets people pick pictures out of their library. The phone's own picker
/// shows it to them, so the app never sees more than what they pick, and has
/// to ask for nothing.
class PicturePicker {
  const PicturePicker();

  static const _channel = MethodChannel('com.dutyit.app/pictures');

  /// More would take the phone long to read, and are a whole year of months.
  static const most = 12;

  /// What was picked, in that order. Empty when the person left the picker.
  Future<List<PictureLoader>> pick({int most = PicturePicker.most}) async {
    final count = await _channel.invokeMethod<int>('pick', most) ?? 0;
    return [
      for (var index = 0; index < count; index++)
        () => _channel.invokeMethod<Uint8List>('read', index),
    ];
  }

  /// Lets go of what was picked last.
  Future<void> forget() => _channel.invokeMethod<void>('forget');
}
