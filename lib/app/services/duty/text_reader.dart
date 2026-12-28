import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/table_names.dart';
import 'package:flutter/services.dart';

/// Has the phone read what is written on a picture. It does that by itself:
/// neither the picture nor a word of it is sent anywhere.
class TextReader {
  const TextReader();

  static const _channel = MethodChannel('com.dutyit.app/pictures');

  /// Null where the phone cannot, as Android and older iPhones.
  Future<List<FoundText>?> read(CaptureImage picture) async {
    final List<Map<Object?, Object?>>? lines;
    try {
      lines = await _channel.invokeListMethod('readText', {
        'pixels': picture.bytes,
        'width': picture.width,
        'height': picture.height,
      });
    } on MissingPluginException {
      return null;
    }
    if (lines == null) return null;
    int at(Map<Object?, Object?> line, String side) =>
        (line[side]! as num).round();
    return [
      for (final line in lines)
        FoundText(
          line['text']! as String,
          CaptureBox(
            at(line, 'left'),
            at(line, 'top'),
            at(line, 'right'),
            at(line, 'bottom'),
          ),
          isSure: line['sure']! as bool,
        ),
    ];
  }
}
