import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/pictures/cut_lines.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';

/// A sticker that was made just now, with all that is drawn of it while it
/// comes off its sheet.
class NewSticker {
  NewSticker._({
    required this.front,
    required this.back,
    required this.light,
    required this.cut,
    required this.glow,
  });

  /// Its picture, which belongs to somebody else.
  final ui.Image front;

  /// The paper on its back.
  final ui.Image back;

  /// Its shape in white, for light and shade.
  final ui.Image light;

  /// The line it is cut out along, from 0 to 1 across and down.
  final ui.Path cut;

  /// The colour that shines around it.
  final ui.Color glow;

  ui.Size get size => ui.Size(front.width.toDouble(), front.height.toDouble());

  /// One of a few large pixels shows them.
  ui.FilterQuality get quality => front.width <= 64 && front.height <= 64
      ? ui.FilterQuality.none
      : ui.FilterQuality.medium;

  static Future<NewSticker> of(ui.Image picture) async {
    final data = await picture.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    final pixels = Pixels(
      data!.buffer.asUint8List(),
      width: picture.width,
      height: picture.height,
    );
    final cut = ui.Path();
    final isSmooth = picture.width > 64 || picture.height > 64;
    for (final line in CutLines.around(pixels, isSmooth: isSmooth)) {
      cut.addPolygon([
        for (final (x, y) in line)
          ui.Offset(x / picture.width, y / picture.height),
      ], true);
    }
    return NewSticker._(
      front: picture,
      back: _filled(picture, const ui.Color(0xFFF4F1EA)),
      light: _filled(picture, const ui.Color(0xFFFFFFFF)),
      cut: cut,
      glow: _glowOf(pixels),
    );
  }

  static ui.Image _filled(ui.Image picture, ui.Color color) {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImage(
      picture,
      ui.Offset.zero,
      ui.Paint()..colorFilter = ui.ColorFilter.mode(color, ui.BlendMode.srcIn),
    );
    final drawn = recorder.endRecording();
    final image = drawn.toImageSync(picture.width, picture.height);
    drawn.dispose();
    return image;
  }

  /// What there is most colour of, as bright as a lamp.
  static ui.Color _glowOf(Pixels pixels) {
    var r = 0.0, g = 0.0, b = 0.0, all = 0.0;
    for (var i = 0; i < pixels.bytes.length; i += 4 * 7) {
      if (pixels.bytes[i + 3] < 128) continue;
      final [red, green, blue] = pixels.bytes.sublist(i, i + 3);
      final weight =
          .5 +
          math.max(red, math.max(green, blue)) -
          math.min(red, math.min(green, blue));
      r += red * weight;
      g += green * weight;
      b += blue * weight;
      all += weight;
    }
    if (all == 0) return const ui.Color(0xFF8EA2FF);
    final most = math.max(r, math.max(g, b)),
        least = math.min(r, math.min(g, b));
    // Of something grey it is the blue of the stage.
    if (most - least < most * .12) return const ui.Color(0xFF8EA2FF);
    double lit(double part) => .32 + .68 * (part - least) / (most - least);
    return ui.Color.from(alpha: 1, red: lit(r), green: lit(g), blue: lit(b));
  }

  void dispose() {
    back.dispose();
    light.dispose();
  }
}
