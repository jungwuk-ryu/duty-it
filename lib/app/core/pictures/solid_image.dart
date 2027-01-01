import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Draws a picture [width] by [height] pixels large. It is handed over as
/// plain pixels: what was drawn on the graphics chip may be upside down for a
/// shader on some of them.
Future<ui.Image> solidImage(
  int width,
  int height,
  void Function(ui.Canvas canvas) draw,
) async {
  final recorder = ui.PictureRecorder();
  draw(ui.Canvas(recorder));
  final drawn = recorder.endRecording();
  final image = await drawn.toImage(width, height);
  drawn.dispose();
  final data = await image.toByteData();
  image.dispose();
  return imageOfPixels(data!.buffer.asUint8List(), width, height);
}

/// [pixels] hold only as much of their colour as can be seen.
Future<ui.Image> imageOfPixels(Uint8List pixels, int width, int height) {
  final made = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels,
    width,
    height,
    ui.PixelFormat.rgba8888,
    made.complete,
  );
  return made.future;
}
