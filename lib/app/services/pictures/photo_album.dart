import 'package:flutter/services.dart';

/// The person's own photos, for a picture they want to keep. The app puts it
/// there and sees none of the others.
class PhotoAlbum {
  const PhotoAlbum();

  static const _channel = MethodChannel('com.dutyit.app/pictures');

  /// Whether the phone takes one without letting the app see them all.
  Future<bool> get canAdd async {
    try {
      return await _channel.invokeMethod<bool>('canSave') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Adds a [picture], a PNG, and tells whether it is there. It is not where
  /// the person said no to it.
  Future<bool> add(Uint8List picture, {required String name}) async {
    try {
      return await _channel.invokeMethod<bool>('save', {
            'picture': picture,
            'name': name,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }
}
