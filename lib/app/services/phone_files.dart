import 'package:flutter/services.dart';

/// Where the person keeps their files, for one they want to keep. The app puts
/// it there and sees none of the others.
class PhoneFiles {
  const PhoneFiles();

  static const _channel = MethodChannel('com.dutyit.app/files');

  /// Whether the phone takes one without letting the app see them all.
  Future<bool> get canAdd async {
    try {
      return await _channel.invokeMethod<bool>('canSave') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Keeps [content] as [name], and tells whether it is there. An iPhone asks
  /// where to: null when the person left without an answer.
  Future<bool?> add(
    Uint8List content, {
    required String name,
    required String type,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('save', {
        'content': content,
        'name': name,
        'type': type,
      });
    } on PlatformException {
      return false;
    }
  }
}
